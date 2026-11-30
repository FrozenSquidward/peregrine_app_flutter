import 'dart:developer' as developer;

const String _prefix = 'Peregrine';

/// 统一日志出口。敏感字段（token / pin / nonce / secret / publicKey 以外的凭据）
/// 一律在落日志前脱敏，避免真机日志泄露凭据。
class Log {
  static void info(String tag, String message) {
    developer.log('[$tag] ${Log.redact(message)}', name: '$_prefix.info');
  }

  static void warn(String tag, String message) {
    developer.log('[$tag] ${Log.redact(message)}', name: '$_prefix.warn');
  }

  static void error(String tag, String message) {
    developer.log('[$tag] ${Log.redact(message)}', name: '$_prefix.error');
  }

  static void debug(String tag, String message) {
    developer.log('[$tag] ${Log.redact(message)}', name: '$_prefix.debug');
  }

  /// 将常见敏感键值替换为 ***；不改变其余内容。
  static String redact(String text) {
    String result = text;
    // PEM 私钥/公钥整段脱敏，避免导出密钥时进入日志。
    result = result.replaceAllMapped(
      RegExp(r'-----BEGIN [A-Z ]+-----[\s\S]*?-----END [A-Z ]+-----'),
      (_) => '***PEM***',
    );
    result = result.replaceAllMapped(
      RegExp(r'("?(?:deviceToken|token|pin|nonce|secret|password|api[_-]?key|private[_-]?key)"?\s*[:=]\s*"?)([^",\s}]+)', caseSensitive: false),
      (m) => '${m.group(1)}***',
    );
    result = result.replaceAllMapped(
      RegExp(r'(Bearer\s+)[A-Za-z0-9._\-]+', caseSensitive: false),
      (m) => '${m.group(1)}***',
    );
    // JWT 形态的长串。
    result = result.replaceAllMapped(
      RegExp(r'\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\b'),
      (_) => '***JWT***',
    );
    return result;
  }
}
