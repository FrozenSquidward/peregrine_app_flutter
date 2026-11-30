import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../common/log/logger.dart';

/// device token 在 SecureStore 中的别名。
///
/// 与 HarmonyOS 源实现 [tokenAlias] 语义一致：按 deviceId 隔离多设备 token。
String tokenAlias(String deviceId) => 'device-token.$deviceId';

/// Hardware-backed 安全存储封装。
///
/// 对应 HarmonyOS `@kit.AssetStoreKit` 的 Asset 存取；
/// 迁移到 Flutter 后使用 `flutter_secure_storage` 插件（Android Keystore / iOS Keychain）。
/// 只用于 deviceToken / Ed25519 密钥对等敏感凭据，禁止写入普通业务数据。
class SecureStore {
  SecureStore._();

  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    iOptions: IOSOptions.defaultOptions,
    // Android 默认使用 EncryptedSharedPreferences（AES256-SIV + Keystore 生成密钥），
    // 与 HarmonyOS Asset 的 SecurityLevel.S3 语义接近：仅首次解锁后可读、不参与云同步。
  );

  /// 写入凭据。若别名已存在则覆盖。
  static Future<void> put(String alias, String secret) async {
    try {
      await _storage.write(key: alias, value: secret);
    } catch (e, st) {
      Log.error('SecureStore', '写入凭据失败 alias=$alias err=$e');
      Error.throwWithStackTrace(
        Exception('SecureStore 写入失败：$e'),
        st,
      );
    }
  }

  /// 读取凭据。不存在返回 null；读取异常抛出。
  static Future<String?> get(String alias) async {
    try {
      final value = await _storage.read(key: alias);
      // flutter_secure_storage 不存在时返回 null，与 HarmonyOS 的 undefined 语义对齐。
      return value;
    } catch (e, st) {
      Log.error('SecureStore', '读取凭据失败 alias=$alias err=$e');
      Error.throwWithStackTrace(
        Exception('SecureStore 读取失败：$e'),
        st,
      );
    }
  }

  /// 删除凭据。不存在视为已删除（幂等）。
  static Future<void> remove(String alias) async {
    try {
      await _storage.delete(key: alias);
    } catch (_) {
      // 幂等：删除失败（含不存在场景）一律忽略。
    }
  }

  /// 供上层诊断用：清空整个 SecureStore。谨慎调用。
  static Future<void> clearAll() async {
    await _storage.deleteAll();
  }
}
