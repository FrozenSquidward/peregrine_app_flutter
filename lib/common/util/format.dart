/// 时间 / 字节 / 地址等格式化与校验工具。
library;

class EndpointCheck {
  bool ok = false;
  String normalized = '';
  String message = '';
}

const String _wsPrefix = 'ws://';
const String _wssPrefix = 'wss://';
const String _muxPath = '/api/mobile.mux';

/// 格式化相对时间（毫秒时间戳）。
String formatRelativeTime(int timestamp) {
  final int now = DateTime.now().millisecondsSinceEpoch;
  final int diff = now - timestamp;
  if (diff < 60000) return '刚刚';
  if (diff < 3600000) return '${(diff / 60000).floor()} 分钟前';
  if (diff < 86400000) return '${(diff / 3600000).floor()} 小时前';
  if (diff < 7 * 86400000) return '${(diff / 86400000).floor()} 天前';
  final DateTime date = DateTime.fromMillisecondsSinceEpoch(timestamp);
  return '${date.month} 月 ${date.day} 日';
}

/// 格式化字节大小。
String formatBytes(int bytes) {
  if (bytes < 1024) return '${bytes}B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)}KB';
  if (bytes < 1024 * 1024 * 1024) return '${(bytes / 1024 / 1024).toStringAsFixed(1)}MB';
  return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(2)}GB';
}

/// 校验并归一化手动输入的 endpoint：
/// - 无 scheme 时补 ws://
/// - 公网地址强制 wss://（除非 allowInsecureWs 为 true）
/// - 缺少路径时补 /api/mobile.mux
EndpointCheck checkEndpoint(String raw, {bool allowInsecureWs = false}) {
  final EndpointCheck result = EndpointCheck();
  String value = raw.trim();
  if (value.isEmpty) {
    result.message = '请输入 PC 端地址';
    return result;
  }
  if (!value.startsWith(_wsPrefix) && !value.startsWith(_wssPrefix)) {
    value = '$_wsPrefix$value';
  }
  final bool secure = value.startsWith(_wssPrefix);
  final String rest = secure
      ? value.substring(_wssPrefix.length)
      : value.substring(_wsPrefix.length);
  if (rest.isEmpty) {
    result.message = '地址缺少主机名';
    return result;
  }
  final int slash = rest.indexOf('/');
  final String hostPort = slash >= 0 ? rest.substring(0, slash) : rest;
  String path = slash >= 0 ? rest.substring(slash) : '';
  if (!_isValidHostPort(hostPort)) {
    result.message = '地址不合法';
    return result;
  }
  final String host = _stripPort(hostPort);
  if (host.isEmpty) {
    result.message = '地址缺少主机名';
    return result;
  }
  if (!secure && !_isPrivateHost(host) && !allowInsecureWs) {
    result.message = '公网连接必须使用加密地址（wss://），可在设置中开启「允许不加密连接（仅调试）」';
    return result;
  }
  if (path.isEmpty || path == '/') {
    path = _muxPath;
  }
  result.ok = true;
  result.normalized = '${secure ? _wssPrefix : _wsPrefix}$hostPort$path';
  return result;
}

/// 校验 host[:port]：拒绝 userinfo、空格、非法字符与越界端口。
bool _isValidHostPort(String hostPort) {
  if (hostPort.isEmpty || hostPort.length > 300) return false;
  String host = '';
  String portText = '';
  if (hostPort.startsWith('[')) {
    final int end = hostPort.indexOf(']');
    if (end <= 1) return false;
    host = hostPort.substring(1, end);
    final String tail = hostPort.substring(end + 1);
    if (tail.isNotEmpty) {
      if (!tail.startsWith(':')) return false;
      portText = tail.substring(1);
    }
  } else {
    final int colon = hostPort.indexOf(':');
    if (colon >= 0) {
      host = hostPort.substring(0, colon);
      portText = hostPort.substring(colon + 1);
    } else {
      host = hostPort;
    }
  }
  if (host.isEmpty || host.length > 253) return false;
  const String allowed =
      'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-.';
  for (int i = 0; i < host.length; i++) {
    if (!allowed.contains(host[i])) return false;
  }
  if (portText.isNotEmpty) {
    if (portText.length > 5) return false;
    for (int i = 0; i < portText.length; i++) {
      final int code = portText.codeUnitAt(i);
      if (code < 48 || code > 57) return false; // '0' = 48, '9' = 57
    }
    final int? port = int.tryParse(portText);
    if (port == null || port < 1 || port > 65535) return false;
  }
  return true;
}

String _stripPort(String hostPort) {
  if (hostPort.startsWith('[')) {
    final int end = hostPort.indexOf(']');
    return end > 0 ? hostPort.substring(1, end) : '';
  }
  final int colon = hostPort.indexOf(':');
  return colon >= 0 ? hostPort.substring(0, colon) : hostPort;
}

bool _isPrivateHost(String host) {
  final String value = host.toLowerCase();
  if (value == 'localhost' || value.endsWith('.local')) return true;
  // IPv6：回环、ULA(fc00::/7)、链路本地(fe80::/10)。
  if (value == '::1' || value == '0:0:0:0:0:0:0:1') return true;
  if (value.startsWith('fc') || value.startsWith('fd')) return true;
  if (value.startsWith('fe8') ||
      value.startsWith('fe9') ||
      value.startsWith('fea') ||
      value.startsWith('feb')) {
    return true;
  }
  final List<String> parts = value.split('.');
  if (parts.length != 4) return false;
  final int? a = int.tryParse(parts[0]);
  final int? b = int.tryParse(parts[1]);
  if (a == null || b == null) return false;
  if (a == 127 || a == 10) return true;
  if (a == 192 && b == 168) return true;
  if (a == 172 && b >= 16 && b <= 31) return true;
  if (a == 169 && b == 254) return true;
  return false;
}
