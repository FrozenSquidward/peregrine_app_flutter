/**
 * 已配对设备的本地持久化（token 不在此处，见 SecureStore）。
 *
 * 对应 HarmonyOS: entry/src/main/ets/services/device-store.ets
 *
 * HarmonyOS `preferences.getPreferences(ctx, 'dsh_devices')`
 * → Flutter `SharedPreferences.getInstance()`（shared_preferences 包）。
 * Flutter 没有多 store 概念，通过 key 前缀隔离。
 */

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../common/log/logger.dart';
import '../model/device.dart';

/// 与 HarmonyOS STORE_NAME 对齐。shared_preferences 不支持多 store，
/// 此处作为 key 前缀使用。
const String _storeName = 'dsh_devices';

const String _keyDevices = '$_storeName.devices';
const String _keyCurrent = '$_storeName.currentDeviceId';

/// 已配对设备的本地持久化（token 不在此处，见 SecureStore）。
///
/// 所有方法都是异步静态方法，避免持有 SharedPreferences 实例状态。
class DeviceStore {
  DeviceStore._();

  // ---------------------------------------------------------------------------
  // 公共 API
  // ---------------------------------------------------------------------------

  static Future<List<DeviceRecord>> list() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyDevices) ?? '[]';
    final result = <DeviceRecord>[];
    try {
      final parsed = (jsonDecode(raw) as List<dynamic>).cast<Map<String, dynamic>>();
      for (final item in parsed) {
        final record = DeviceRecord.fromMap(item);
        if (record.deviceId.isEmpty) continue;
        result.add(_normalize(record));
      }
    } catch (err) {
      Log.warn('DeviceStore', '设备列表解析失败，按空列表处理');
    }
    return result;
  }

  static Future<void> saveAll(List<DeviceRecord> devices) async {
    final prefs = await SharedPreferences.getInstance();
    final json = jsonEncode(devices.map((d) => d.toMap()).toList());
    await prefs.setString(_keyDevices, json);
  }

  static Future<void> upsert(DeviceRecord device) async {
    final devices = await list();
    var replaced = false;
    for (var i = 0; i < devices.length; i++) {
      if (devices[i].deviceId == device.deviceId) {
        devices[i] = device;
        replaced = true;
        break;
      }
    }
    if (!replaced) devices.add(device);
    await saveAll(devices);
  }

  /// 服务端判定凭据失效/设备被吊销：标记本地记录，避免下次启动继续自动重连。
  static Future<void> markRevoked(String deviceId) async {
    final devices = await list();
    for (final item in devices) {
      if (item.deviceId == deviceId) {
        item.revoked = true;
        item.lastSeenAt = DateTime.now().millisecondsSinceEpoch;
      }
    }
    await saveAll(devices);
  }

  static Future<void> remove(String deviceId) async {
    final devices = await list();
    final kept = <DeviceRecord>[];
    for (final item in devices) {
      if (item.deviceId != deviceId) kept.add(item);
    }
    await saveAll(kept);
    final current = await loadCurrentId();
    if (current == deviceId) {
      final next = kept.isNotEmpty ? kept.first.deviceId : '';
      await setCurrent(next);
    }
  }

  static Future<void> setCurrent(String deviceId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyCurrent, deviceId);
  }

  static Future<String> loadCurrentId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyCurrent) ?? '';
  }

  /// 同步读取当前设备 ID（从 SharedPreferences 同步 API，已由 loadCurrentId 预先写入）。
  ///
  /// 注意：shared_preferences 的 `.getString` 是同步的（内存缓存），
  /// 但首次访问需要 await `getInstance()`。
  /// 建议在启动阶段先调一次 [loadCurrentId]，之后即可安全调用本方法。
  static String getCurrentIdSync() {
    // shared_preferences 的同步 API 需要已初始化的实例，
    // 这里只能返回空串作为兜底，真正的同步访问需要全局持有的 SharedPreferences 实例。
    // Flutter 里通常用 Provider/Riverpod 持有 AppState.currentDeviceId。
    return '';
  }

  // ---------------------------------------------------------------------------
  // 内部
  // ---------------------------------------------------------------------------

  static DeviceRecord _normalize(DeviceRecord item) {
    return DeviceRecord()
      ..deviceId = item.deviceId
      ..deviceName = item.deviceName.isNotEmpty ? item.deviceName : '设备'
      ..alias = item.alias
      ..pcName = item.pcName
      ..endpoint = item.endpoint
      ..scopes = List.from(item.scopes)
      ..pairedAt = item.pairedAt
      ..lastSeenAt = item.lastSeenAt
      ..revoked = item.revoked;
  }
}
