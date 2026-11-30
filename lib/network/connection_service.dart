/**
 * 单活跃连接：任一时刻只与当前设备保持一条业务连接。
 * 负责 hello 鉴权、鉴权字段注入、心跳、退避重连与通知分发。
 *
 * 对应 HarmonyOS entry/src/main/ets/network/connection-service.ets 的 ConnectionService 类。
 */

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import '../common/log/logger.dart';
import '../model/device.dart';
import '../providers/app_state.dart';
import '../services/secure_store.dart';
import '../services/device_store.dart';
import 'protocol_constants.dart';
import 'protocol_models.dart';
import 'ws_channel.dart';

class ConnStates {
  static const String idle = 'idle';
  static const String connecting = 'connecting';
  static const String online = 'online';
  static const String reconnecting = 'reconnecting';
  static const String offline = 'offline';
  static const String invalid = 'invalid';
}

class ConnectionService {
  WsChannel? _channel;
  String _deviceId = '';
  String _deviceName = '';
  String _token = '';
  String _endpoint = '';
  String _state = ConnStates.idle;

  bool _manualClose = false;
  int _reconnectAttempt = 0;
  Timer? _reconnectTimer;
  Timer? _heartbeatTimer;

  final List<void Function(String event, Object payload)> _handlers = [];
  final AppState _stateProvider;

  ConnectionService(this._stateProvider);

  Future<void> connect(DeviceRecord device) async {
    teardown();
    _deviceId = device.deviceId;
    _deviceName = device.alias.isNotEmpty ? device.alias : device.deviceName;
    _endpoint = device.endpoint;
    final token = await SecureStore.get(tokenAlias(device.deviceId));
    _token = token ?? '';
    _manualClose = false;
    _reconnectAttempt = 0;

    _stateProvider.updateDeviceIds(_deviceId);
    _stateProvider.updateDeviceName(_deviceName);
    _stateProvider.updatePcName('');

    if (device.revoked) {
      setState(ConnStates.invalid, '配对已失效，请在 PC 端重新配对');
      return;
    }
    if (_token.isEmpty) {
      setState(ConnStates.invalid, '未配对，请重新扫码配对');
      return;
    }
    openChannel();
  }

  void disconnect() {
    _manualClose = true;
    _stopHeartbeat();
    _clearReconnect();
    final ch = _channel;
    _channel = null;
    ch?.close();
    setState(ConnStates.idle);
    _stateProvider.updatePcName('');
    _stateProvider.updateDeviceName('');
  }

  Future<void> reconnectNow() async {
    if (_endpoint.isEmpty || _token.isEmpty) return;
    _clearReconnect();
    _reconnectAttempt = 0;
    _manualClose = false;
    final ch = _channel;
    _channel = null;
    ch?.close();
    openChannel();
  }

  Future<Object> request(String method, Object params, [int timeoutMs = rpcTimeoutMs]) async {
    final ch = _channel;
    if (ch == null) throw RpcError('OFFLINE', '设备未连接');
    return ch.request(method, authBody(method, params), timeoutMs);
  }

  StreamHandle requestStream(
    String method,
    Object params,
    void Function(Object) onItem,
    int timeoutMs,
  ) {
    final ch = _channel;
    if (ch == null) {
      final handle = StreamHandle();
      handle.done = Future.error(RpcError('OFFLINE', '设备未连接'));
      return handle;
    }
    return ch.requestStream(method, authBody(method, params), onItem, timeoutMs);
  }

  String getState() => _state;
  bool isOnline() => _state == ConnStates.online;

  void Function() onNotification(void Function(String event, Object payload) handler) {
    _handlers.add(handler);
    return () {
      _handlers.remove(handler);
    };
  }

  // ---------------- 内部 ----------------

  void teardown() {
    _manualClose = true;
    _stopHeartbeat();
    _clearReconnect();
    final ch = _channel;
    _channel = null;
    ch?.close();
    _manualClose = false;
  }

  void openChannel() {
    setState(ConnStates.connecting);
    final ch = WsChannel();
    _channel = ch;
    ch.onText = (text) => _handleNotificationFrame(text);
    ch.onClose = () => _onChannelClosed(ch);

    ch.open(_endpoint, helloTimeoutMs).then((_) {
      if (_channel != ch) return;
      handshake(ch).catchError((err) {
        if (_channel != ch) return;
        final code = err is RpcError ? err.code : 'NETWORK';
        if (code == 'AUTH_FAILED' || code == 'PROTOCOL_MISMATCH' || code == 'DEVICE_REVOKED') {
          _manualClose = true;
          _channel = null;
          ch.close();
          _stateProvider.updatePcName('');
          if (code != 'PROTOCOL_MISMATCH') {
            _markPairingInvalid().catchError((_) {});
          }
          setState(ConnStates.invalid, errorText(code));
        } else {
          setState(ConnStates.offline, errorText(code));
          ch.close();
        }
      });
    }).catchError((err) {
      if (_channel != ch) return;
      final code = err is RpcError ? err.code : 'NETWORK';
      setState(ConnStates.offline, errorText(code));
      _onChannelClosed(ch);
    });
  }

  Future<void> handshake(WsChannel ch) async {
    final params = HelloParams()
      ..deviceId = _deviceId
      ..deviceToken = _token;
    final raw = await ch.request(Methods.hello, params, helloTimeoutMs);
    final hello = HelloResult.fromJson(raw as Map<String, dynamic>);

    if (hello.protocolVersion != protocolVersion) {
      throw RpcError('PROTOCOL_MISMATCH', 'PC 端协议版本不兼容');
    }
    if (!hello.paired) {
      await _markPairingInvalid();
      _manualClose = true;
      _channel = null;
      ch.close();
      _stateProvider.updatePcName('');
      setState(ConnStates.invalid, '配对已失效，请在 PC 端重新配对');
      return;
    }
    _stateProvider.updatePcName(hello.pcName);
    _stateProvider.updateCapabilities(hello.capabilities ?? []);
    _reconnectAttempt = 0;
    setState(ConnStates.online);
    _startHeartbeat();
  }

  /// 服务端判定凭据失效/设备被吊销：清 token 并标记本地记录，避免下次启动继续自动重连。
  Future<void> _markPairingInvalid() async {
    _token = '';
    await SecureStore.remove(tokenAlias(_deviceId));
    try {
      await DeviceStore.markRevoked(_deviceId);
    } catch (e) {
      Log.warn('Connection', '标记设备配对失效失败');
    }
  }

  void _onChannelClosed(WsChannel ch) {
    if (_channel != ch) return;
    _channel = null;
    _stopHeartbeat();
    if (_manualClose) {
      setState(ConnStates.idle);
      return;
    }
    if (_endpoint.isEmpty) {
      setState(ConnStates.idle);
      return;
    }
    scheduleReconnect();
  }

  void scheduleReconnect() {
    if (_reconnectTimer != null) return;
    // 指数退避：1s、2s、4s……封顶 30s。注意 Dart 的 ^ 是按位异或，不是幂运算。
    final delay = Duration(
      milliseconds: math.min(30000, 1000 * math.pow(2, _reconnectAttempt).toInt()),
    );
    _reconnectAttempt++;
    setState(
      ConnStates.reconnecting,
      '连接已断开，${delay.inSeconds} 秒后重试',
    );
    _reconnectTimer = Timer(delay, () {
      _reconnectTimer = null;
      openChannel();
    });
  }

  void _clearReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  void _startHeartbeat() {
    _stopHeartbeat();
    _heartbeatTimer = Timer.periodic(
      Duration(milliseconds: heartbeatMs),
      (_) async {
        try {
          await ping();
        } catch (err) {
          final code = err is RpcError ? err.code : 'NETWORK';
          Log.warn('Connection', '心跳失败 code=$code');
          final ch = _channel;
          _channel = null;
          ch?.close();
          if (code == 'AUTH_FAILED' || code == 'DEVICE_REVOKED' || code == 'PROTOCOL_MISMATCH') {
            _manualClose = true;
            _stopHeartbeat();
            _stateProvider.updatePcName('');
            if (code != 'PROTOCOL_MISMATCH') {
              _markPairingInvalid().catchError((_) {});
            }
            setState(ConnStates.invalid, errorText(code));
            return;
          }
          scheduleReconnect();
        }
      },
    );
  }

  void _stopHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
  }

  Future<void> ping() async {
    await request(Methods.ping, const EmptyParams(), 15000);
  }

  Map<String, dynamic> authBody(String method, Object params) {
    final body = <String, dynamic>{};
    // params 可能是 Map，也可能是带 toJson() 的参数对象（EmptyParams/SessionHistoryParams 等）。
    final dynamic raw = params;
    final Map<String, dynamic> source = raw is Map<String, dynamic>
        ? raw
        : (raw.toJson() as Map<String, dynamic>);
    for (final key in source.keys) {
      body[key] = source[key];
    }
    if (method != Methods.hello && method != Methods.pairRequest) {
      body['deviceId'] = _deviceId;
      body['deviceToken'] = _token;
    }
    return body;
  }

  void setState(String state, [String error = '']) {
    _state = state;
    _stateProvider.updateConnectionState(state, error, _endpoint);
    Log.info('Connection', 'state=$state${error.isNotEmpty ? ' error=$error' : ''}');
  }

  void _handleNotificationFrame(String text) {
    Map<String, dynamic> frame;
    try {
      frame = jsonDecode(text) as Map<String, dynamic>;
    } catch (e) {
      return;
    }
    if (frame['type'] != 'notification' || frame['event'] == null) return;
    final event = frame['event'] as String;
    final payload = frame['payload'] ?? const EmptyResult();
    for (final handler in _handlers) {
      handler(event, payload);
    }
  }
}
