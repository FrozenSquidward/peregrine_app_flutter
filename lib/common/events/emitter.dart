import 'dart:async';

import 'package:event_bus/event_bus.dart';

/// 服务层 → UI 的事件 ID。后续会话流、审批事件在此扩展。
class Events {
  static const int notification = 1001;
}

/// 推送给 UI 的通知帧（payload 保持原始 JSON 对象，由消费方按事件名解析）。
class NotificationEvent {
  final String event;
  final Map<String, dynamic> payload;

  NotificationEvent(this.event, this.payload);
}

/// 全局事件总线实例
final EventBus _eventBus = EventBus();

/// 推送通知事件
void emitNotification(String event, Map<String, dynamic> payload) {
  _eventBus.fire(NotificationEvent(event, payload));
}

/// 订阅通知事件
StreamSubscription<NotificationEvent> subscribeNotification(
    void Function(String event, Map<String, dynamic> payload) handler) {
  return _eventBus.on<NotificationEvent>().listen((event) {
    handler(event.event, event.payload);
  });
}

/// 释放事件总线资源（应用退出时调用）
void disposeEmitter() {
  _eventBus.destroy();
}
