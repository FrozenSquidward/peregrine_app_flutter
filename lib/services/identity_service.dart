import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../common/log/logger.dart';
import 'secure_store.dart';

/// HarmonyOS Preferences store name。Flutter shared_preferences 没有多 store 概念，
/// 我们用这个前缀隔离 key，避免与其他模块的 shared_preferences 键冲突。
const String _storePrefix = 'dsh_identity';

const String _keyDeviceId = '$_storePrefix.deviceId';

/// 设备身份：deviceId（随机 UUID）+ Ed25519 密钥对。
///
/// 与 HarmonyOS 源实现 [Identity] 字段完全对齐。
class Identity {
  String deviceId = '';
  String publicKeyPem = '';
  String privateKeyPem = '';
}

/// 设备身份服务：deviceId 存 shared_preferences，密钥对存 flutter_secure_storage。
///
/// 对应 HarmonyOS `IdentityService`（`@kit.CryptoArchitectureKit` + `@kit.ArkData` Preferences）。
/// 迁移到 Flutter 后使用 `cryptography` 包（Ed25519）、`uuid` 包（v4）、
/// `shared_preferences`（持久化 deviceId）、`flutter_secure_storage`（密钥对）。
class IdentityService {
  IdentityService._();

  static final _ed25519 = Ed25519();

  static Identity? _cached;
  static Future<Identity>? _ensuring;

  // ---------------------------------------------------------------------------
  // 公共 API
  // ---------------------------------------------------------------------------

  /// 获取或创建设备身份。
  ///
  /// 并发调用自动合并：同一时刻多份 Future 共用底层 `loadOrCreate()`，
  /// 避免生成多套密钥对。
  static Future<Identity> ensure() async {
    if (_cached != null) return _cached!;
    final current = _ensuring;
    if (current != null) return current;
    final task = _loadOrCreate();
    _ensuring = task;
    try {
      return await task;
    } finally {
      if (_ensuring == task) _ensuring = null;
    }
  }

  /// Ed25519 签名（base64 编码），签名内容与编码见契约 §5.11。
  static Future<String> sign(String message) async {
    final identity = await ensure();
    final keyPair = await _restoreKeyPairFromPem(identity.privateKeyPem);
    final signature = await _ed25519.sign(
      utf8.encode(message),
      keyPair: keyPair,
    );
    return base64.encode(signature.bytes);
  }

  // ---------------------------------------------------------------------------
  // 私有实现
  // ---------------------------------------------------------------------------

  /// 读取或创建身份；并发由 [ensure] 合并。
  static Future<Identity> _loadOrCreate() async {
    final prefs = await SharedPreferences.getInstance();
    var deviceId = prefs.getString(_keyDeviceId) ?? '';
    if (deviceId.isEmpty) {
      // 使用随机 UUID 作为设备标识，不读取 OAID，避免引入稳定跟踪标识与额外权限。
      deviceId = const Uuid().v4();
      await prefs.setString(_keyDeviceId, deviceId);
    }

    final pubAlias = 'identity.pub.$deviceId';
    final priAlias = 'identity.pri.$deviceId';
    var publicKeyPem = await SecureStore.get(pubAlias);
    var privateKeyPem = await SecureStore.get(priAlias);

    if (publicKeyPem == null ||
        privateKeyPem == null ||
        privateKeyPem.isEmpty) {
      final keyPair = await _ed25519.newKeyPair();
      final publicKey = await keyPair.extractPublicKey();
      final privateKeyBytes = await keyPair.extractPrivateKeyBytes();

      publicKeyPem = _exportPublicPem(publicKey.bytes);
      privateKeyPem = _exportPrivatePem(privateKeyBytes);

      await SecureStore.put(pubAlias, publicKeyPem);
      await SecureStore.put(priAlias, privateKeyPem);
      Log.info('Identity', '已生成新的 Ed25519 设备密钥对');
    }

    final identity = Identity()
      ..deviceId = deviceId
      ..publicKeyPem = publicKeyPem
      ..privateKeyPem = privateKeyPem;
    _cached = identity;
    return identity;
  }

  /// 从 PEM 字符串取完整 DER 字节。
  /// Ed25519 私钥在本项目中统一用 PKCS#8 封装，不能截成裸 seed。
  static List<int> _pemToDer(String pem) {
    final body = pem
        .replaceAll(RegExp(r'-----[^-]+-----'), '')
        .replaceAll(RegExp(r'\s+'), '');
    return base64.decode(body);
  }

  /// 从 PKCS#8 DER（48B）恢复 Ed25519 KeyPair，用于签名。
  /// DER 末尾 32B 即裸私钥。
  static Future<KeyPair> _restoreKeyPairFromPem(String pem) async {
    final der = _pemToDer(pem);
    if (der.length < 32) {
      throw Exception('IdentityService: 私钥 DER 长度异常 (${der.length})');
    }
    final privateKeyBytes = der.sublist(der.length - 32);
    return _ed25519.newKeyPairFromSeed(privateKeyBytes);
  }

  // ---------------------------------------------------------------------------
  // PEM 导出
  // ---------------------------------------------------------------------------

  /// Ed25519 SPKI PEM：30 2a 30 05 06 03 2b 65 70 03 21 00 || 裸公钥(32B)。
  ///
  /// 与 HarmonyOS 源实现完全一致的手工封装路径。
  static String _exportPublicPem(List<int> rawPublicKey) {
    if (rawPublicKey.length != 32) {
      // 兜底：非 32B 场景直接按传入字节做 SPKI 包裹。
      return _wrapPem('PUBLIC KEY', base64.encode(rawPublicKey));
    }
    return _buildSpkiPem(rawPublicKey);
  }

  /// Ed25519 PKCS#8 PEM：30 2e 02 01 00 30 05 06 03 2b 65 70 04 22 04 20 || 裸私钥(32B)。
  ///
  /// 与 HarmonyOS 源实现完全一致的手工封装路径。
  static String _exportPrivatePem(List<int> rawPrivateKey) {
    if (rawPrivateKey.length != 32) {
      return _wrapPem('PRIVATE KEY', base64.encode(rawPrivateKey));
    }
    return _buildPkcs8Pem(rawPrivateKey);
  }

  static String _buildSpkiPem(List<int> raw) {
    const prefix = <int>[
      0x30, 0x2a, 0x30, 0x05, 0x06, 0x03, 0x2b, 0x65,
      0x70, 0x03, 0x21, 0x00,
    ];
    final der = <int>[...prefix, ...raw];
    return _wrapPem('PUBLIC KEY', base64.encode(der));
  }

  static String _buildPkcs8Pem(List<int> raw) {
    const prefix = <int>[
      0x30, 0x2e, 0x02, 0x01, 0x00, 0x30, 0x05, 0x06,
      0x03, 0x2b, 0x65, 0x70, 0x04, 0x22, 0x04, 0x20,
    ];
    final der = <int>[...prefix, ...raw];
    return _wrapPem('PRIVATE KEY', base64.encode(der));
  }

  static String _wrapPem(String label, String base64Text) {
    final buffer = StringBuffer()
      ..writeln('-----BEGIN $label-----');
    var offset = 0;
    while (offset < base64Text.length) {
      final end = (offset + 64 > base64Text.length)
          ? base64Text.length
          : offset + 64;
      buffer.writeln(base64Text.substring(offset, end));
      offset = end;
    }
    buffer.writeln('-----END $label-----');
    return buffer.toString();
  }
}
