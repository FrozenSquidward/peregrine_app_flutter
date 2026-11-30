/**
 * 生物识别：高风险审批批准前必须通过。
 *
 * 对应 HarmonyOS: entry/src/main/ets/services/biometric.ets
 *
 * HarmonyOS `@kit.UserAuthenticationKit` → Flutter `local_auth` 包。
 * HarmonyOS `cryptoFramework.createRandom()` → Dart `Random.secure()` (dart:math)。
 *
 * 注意：local_auth 插件当前版本（>=2.x）未暴露 challenge 接口，
 * challenge 部分简化处理（只做生物识别确认），后续可扩展。
 */

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

import '../common/log/logger.dart';

class BiometricService {
  BiometricService._();

  static final LocalAuthentication _localAuth = LocalAuthentication();

  /// 返回 true 表示通过；抛出 PlatformException 或其他 Error 表示失败。
  /// errorText() 可将错误映射为用户可读提示。
  static Future<bool> authenticate(String title) async {
    // 生成 challenge（16 字节 → base64），目前 local_auth 不暴露 challenge 接口，
    // 仅作为未来扩展的准备。challenge 未参与实际认证流程。
    // TODO: 当 local_auth 提供 challenge 支持时，将 challenge 传入 authenticate()。
    final challengeBytes = List<int>.generate(16, (_) => Random.secure().nextInt(256));
    final challenge = base64Encode(challengeBytes);
    Log.info('Biometric', 'challenge=$challenge');

    // 逐个尝试设备支持的认证类型：优先指纹，其次人脸，最后锁屏密码。
    // iOS 不支持 PIN（Passcode），会抛出 PlatformException，需要降级处理。
    const candidates = [
      BiometricType.fingerprint,
      BiometricType.face,
      // PIN 不被 local_auth 以独立类型暴露，而是通过 authTypes 中的 biometricsWithPasscode 组合，
      // 这里在 tryType 内部通过 checkBiometrics 兜底。
    ];

    String lastError = 'NO_BIOMETRIC';
    for (final type in candidates) {
      try {
        final passed = await _tryType(type, title);
        if (passed) return true;
      } on PlatformException catch (err) {
        lastError = err.code;
        // 用户主动取消或认证已锁定，继续换类型只会反复弹窗。
        if (err.code == 'Canceled' || err.code == 'LockedOut') rethrow;
        Log.warn('Biometric', '认证类型 $type 失败 code=${err.code}');
      } catch (err) {
        lastError = err.toString();
      }
    }

    // 降级到 Passcode/PIN（Android 锁屏密码或 iOS Passcode）。
    try {
      final passed = await _tryPasscode(title);
      if (passed) return true;
    } on PlatformException catch (err) {
      lastError = err.code;
      if (err.code == 'Canceled' || err.code == 'LockedOut') rethrow;
    } catch (err) {
      lastError = err.toString();
    }

    throw PlatformException(
      code: lastError,
      message: messageOf(lastError),
    );
  }

  /// 用单一类型完成一次生物识别；未录入/设备不支持时抛出 PlatformException 供上层降级。
  static Future<bool> _tryType(BiometricType type, String title) async {
    final available = await _localAuth.canCheckBiometrics;
    if (!available) {
      throw PlatformException(code: 'NOT_AVAILABLE', message: '设备不支持生物识别');
    }

    final isSupported = await _localAuth.isDeviceSupported();
    if (!isSupported) {
      throw PlatformException(code: 'NOT_SUPPORTED', message: '设备未录入生物信息');
    }

    // local_auth 不支持按类型单独尝试，每次 authenticate 会弹出所有可用类型。
    // 这里通过 availableBiometrics 检查是否有该类型，有则尝试认证。
    final biometrics = await _localAuth.getAvailableBiometrics();
    if (!biometrics.contains(type)) {
      throw PlatformException(code: 'NOT_ENROLLED', message: '未录入该类型生物信息');
    }

    return _localAuth.authenticate(
      localizedReason: title,
      options: const AuthenticationOptions(
        biometricOnly: true, // 只允许生物识别，不走 PIN 降级
        stickyAuth: true,
      ),
    );
  }

  /// 降级到 Passcode（锁屏密码）。
  static Future<bool> _tryPasscode(String title) async {
    final isSupported = await _localAuth.isDeviceSupported();
    if (!isSupported) {
      throw PlatformException(code: 'NOT_SUPPORTED', message: '设备不支持锁屏密码');
    }

    // biometricOnly: false 允许系统走 Passcode 降级。
    // 注意：iOS 的 Passcode 是在 biometrics 不可用时的自动 fallback；
    // Android 上 biometricOnly: false 会允许用 PIN/Pattern/Password 解锁。
    return _localAuth.authenticate(
      localizedReason: title,
      options: const AuthenticationOptions(
        biometricOnly: false,
        stickyAuth: true,
      ),
    );
  }

  /// 错误码 → 用户可读提示。
  ///
  /// 将 HarmonyOS 125000xx 系列错误码和 Flutter local_auth 的 PlatformException.code
  /// 统一映射为用户可读的中文文案。
  static String messageOf(String code) {
    if (code == '12500010' || code == 'NOT_AVAILABLE' || code == 'NOT_SUPPORTED') {
      return '请先在系统设置中设置锁屏密码或录入指纹/人脸';
    }
    if (code == '12500003' || code == 'Canceled' || code == 'PermanentlyDenied') {
      return '已取消生物识别';
    }
    if (code == '12500009' || code == 'LockedOut' || code == 'DeviceNotSupported') {
      return '生物识别已锁定，请稍后再试';
    }
    if (code == 'NOT_ENROLLED') {
      return '未录入该类型的生物信息';
    }
    return '生物识别不可用（错误码 $code）';
  }
}
