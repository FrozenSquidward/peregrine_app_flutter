/**
 * 底层 WebSocket 通道：只负责建连、帧收发与请求-响应关联，
 * 不含鉴权、心跳与重连（由 ConnectionService 负责）。
 *
 * 对应 HarmonyOS entry/src/main/ets/network/connection-service.ets 的 WsChannel 类。
 */

import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../common/log/logger.dart';
import 'protocol_constants.dart';
import 'protocol_models.dart';

/// 流式请求句柄
class StreamHandle {
  Future<void> done = Future.value();
  void Function() finish = () {};
  void Function() cancel = () {};
}

class _PendingEntry {
  final Completer<Object> completer;
  final Timer timer;
  _PendingEntry({required this.completer, required this.timer});
}

class _StreamEntry {
  final void Function(Object) onItem;
  final Completer<void> resolveDone;
  final Completer<RpcError> rejectDone;
  Timer? timer;
  final int timeoutMs;
  _StreamEntry({
    required this.onItem,
    required this.resolveDone,
    required this.rejectDone,
    this.timer,
    required this.timeoutMs,
  });
}

class WsChannel {
  WebSocketChannel? _ws;
  bool _opened = false;
  bool _closed = false;
  int _nextId = 1;

  final Map<int, _PendingEntry> _pending = {};
  final Map<int, _StreamEntry> _streams = {};

  void Function(String text)? onText;
  void Function()? onClose;

  Future<void> open(String endpoint, int timeoutMs) async {
    if (_opened || _closed) return;

    final uri = Uri.parse(endpoint);
    // pingInterval：协议层保活心跳，避免 NAT/FRP 因连接空闲而静默断开。
    final channel = IOWebSocketChannel.connect(
      uri,
      protocols: [subprotocol],
      pingInterval: const Duration(seconds: 20),
    );
    _ws = channel;

    channel.stream.listen(
      (message) {
        if (_ws != channel) return;
        if (message is String) _handleText(message);
      },
      onDone: () {
        Log.warn('WsChannel', 'WebSocket 连接关闭 (onDone)');
        _handleClosed();
      },
      onError: (error) {
        Log.warn('WsChannel', 'WebSocket 错误: $error');
        _handleClosed();
      },
    );

    try {
      await channel.ready.timeout(Duration(milliseconds: timeoutMs));
      if (_ws != channel) return;
      _opened = true;
      Log.info('WsChannel', 'WebSocket 已连接: $endpoint');
    } catch (e) {
      final error = e is TimeoutException
          ? RpcError('TIMEOUT', '连接超时')
          : RpcError('NETWORK', '无法连接设备');
      _closeQuietly();
      throw error;
    }
  }

  bool isOpen() => _opened;

  Future<Object> request(String method, Object params, int timeoutMs) {
    if (!_opened || _ws == null) {
      return Future.error(RpcError('OFFLINE', '连接未建立'));
    }
    final id = _nextId++;
    final frame = <String, dynamic>{
      'type': 'rpc',
      'id': id,
      'method': method,
      'params': params,
    };
    final text = jsonEncode(frame);

    final completer = Completer<Object>();
    final timer = Timer(Duration(milliseconds: timeoutMs), () {
      if (_pending.containsKey(id)) {
        _pending.remove(id);
        completer.completeError(RpcError('TIMEOUT', '请求超时'));
      }
    });
    _pending[id] = _PendingEntry(completer: completer, timer: timer);

    try {
      _ws!.sink.add(text);
    } catch (e) {
      timer.cancel();
      _pending.remove(id);
      completer.completeError(RpcError('NETWORK', '发送请求失败'));
    }
    return completer.future;
  }

  StreamHandle requestStream(
    String method,
    Object params,
    void Function(Object result) onItem,
    int timeoutMs,
  ) {
    final handle = StreamHandle();
    if (!_opened || _ws == null) {
      handle.done = Future.error(RpcError('OFFLINE', '连接未建立'));
      return handle;
    }

    final id = _nextId++;
    final completerDone = Completer<void>();
    final rejectDone = Completer<RpcError>();
    handle.done = Future.any([completerDone.future, rejectDone.future]);

    final streamEntry = _StreamEntry(
      onItem: onItem,
      resolveDone: completerDone,
      rejectDone: rejectDone,
      timer: Timer(Duration(milliseconds: timeoutMs), () {
        _failStream(id, RpcError('TIMEOUT', '传输超时'));
      }),
      timeoutMs: timeoutMs,
    );
    _streams[id] = streamEntry;

    handle.finish = () => _finishStream(id);
    handle.cancel = () => _finishStream(id);

    final frame = <String, dynamic>{
      'type': 'rpc',
      'id': id,
      'method': method,
      'params': params,
    };
    try {
      _ws!.sink.add(jsonEncode(frame));
    } catch (e) {
      _failStream(id, RpcError('NETWORK', '发送请求失败'));
    }
    return handle;
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _opened = false;
    _rejectPending(RpcError('OFFLINE', '连接已关闭'));
    _rejectStreams(RpcError('OFFLINE', '连接已断开'));

    final ws = _ws;
    _ws = null;
    try {
      ws?.sink.close();
    } catch (_) {}

    final cb = onClose;
    onClose = null;
    cb?.call();
  }

  void _handleText(String text) {
    RawFrame frame;
    try {
      frame = RawFrame.fromJson(jsonDecode(text) as Map<String, dynamic>);
    } catch (e) {
      Log.warn('WsChannel', '收到非法 JSON 帧，已忽略');
      return;
    }

    if (frame.type == 'rpcResult' && frame.id != null) {
      final id = frame.id!;

      final stream = _streams[id];
      if (stream != null) {
        stream.timer?.cancel();
        if (frame.ok == true) {
          stream.timer = Timer(Duration(milliseconds: stream.timeoutMs), () {
            _failStream(id, RpcError('TIMEOUT', '传输超时'));
          });
          stream.onItem(frame.result ?? EmptyResult());
        } else {
          final code = frame.error?.code ?? 'INTERNAL_ERROR';
          final msg = frame.error?.message ?? '请求失败';
          _failStream(id, RpcError(code, msg));
        }
        return;
      }

      final pending = _pending[id];
      if (pending != null) {
        _pending.remove(id);
        pending.timer.cancel();
        if (frame.ok == true) {
          if (!pending.completer.isCompleted) {
            pending.completer.complete(frame.result ?? EmptyResult());
          }
        } else {
          final code = frame.error?.code ?? 'INTERNAL_ERROR';
          final msg = frame.error?.message ?? '请求失败';
          if (!pending.completer.isCompleted) {
            pending.completer.completeError(RpcError(code, msg));
          }
        }
        return;
      }
    }

    final cb = onText;
    if (cb != null) cb(text);
  }

  void _handleClosed() {
    if (_closed) return;
    _closed = true;
    _opened = false;
    _rejectPending(RpcError('OFFLINE', '连接已断开'));
    _rejectStreams(RpcError('OFFLINE', '连接已断开'));

    final cb = onClose;
    onClose = null;
    cb?.call();
  }

  void _closeQuietly() {
    final ws = _ws;
    _ws = null;
    _opened = false;
    _closed = true;
    try {
      ws?.sink.close();
    } catch (_) {}
  }

  void _rejectPending(RpcError error) {
    final list = _pending.values.toList();
    _pending.clear();
    for (final entry in list) {
      entry.timer.cancel();
      if (!entry.completer.isCompleted) {
        entry.completer.completeError(error);
      }
    }
  }

  void _rejectStreams(RpcError error) {
    final list = _streams.values.toList();
    _streams.clear();
    for (final entry in list) {
      entry.timer?.cancel();
      if (!entry.rejectDone.isCompleted) {
        entry.rejectDone.complete(error);
      }
    }
  }

  void _finishStream(int id) {
    final entry = _streams.remove(id);
    if (entry == null) return;
    entry.timer?.cancel();
    if (!entry.resolveDone.isCompleted) {
      entry.resolveDone.complete();
    }
  }

  void _failStream(int id, RpcError error) {
    final entry = _streams.remove(id);
    if (entry == null) return;
    entry.timer?.cancel();
    if (!entry.rejectDone.isCompleted) {
      entry.rejectDone.complete(error);
    }
  }
}
