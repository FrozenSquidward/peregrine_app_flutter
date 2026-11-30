// 对应 HarmonyOS: entry/src/main/ets/model/chat.ets
// 会话消息模型：把 dsh 的 SessionEventNode 归约成可渲染的 ChatItem 列表。

import '../network/protocol_models.dart';

// ---------------------------------------------------------------------------
// 内部数据类（对应 ArkTS 中的 interface）
// ---------------------------------------------------------------------------

class ContentPart {
  String? type;
  String? text;
  String? name;
  String? arguments;

  ContentPart();

  factory ContentPart.fromJson(Map<String, dynamic> json) {
    return ContentPart()
      ..type = json['type'] as String?
      ..text = json['text'] as String?
      ..name = json['name'] as String?
      ..arguments = json['arguments'] as String?;
  }
}

class MessageBody {
  List<ContentPart>? content;

  MessageBody();

  factory MessageBody.fromJson(Map<String, dynamic> json) {
    final list = json['content'] as List<dynamic>?;
    return MessageBody()
      ..content = list?.map((e) => ContentPart.fromJson(e as Map<String, dynamic>)).toList();
  }
}

class UserMessageData {
  List<ContentPart>? content;

  UserMessageData();

  factory UserMessageData.fromJson(Map<String, dynamic> json) {
    final list = json['content'] as List<dynamic>?;
    return UserMessageData()
      ..content = list?.map((e) => ContentPart.fromJson(e as Map<String, dynamic>)).toList();
  }
}

class AssistantMessageData {
  int? turn;
  int? step;
  MessageBody? message;
  List<StreamEntry>? stream;

  AssistantMessageData();

  factory AssistantMessageData.fromJson(Map<String, dynamic> json) {
    final streamList = json['stream'] as List<dynamic>?;
    return AssistantMessageData()
      ..turn = json['turn'] as int?
      ..step = json['step'] as int?
      ..message = json['message'] != null
          ? MessageBody.fromJson(json['message'] as Map<String, dynamic>)
          : null
      ..stream = streamList?.map((e) => StreamEntry.fromJson(e as Map<String, dynamic>)).toList();
  }
}

class StreamEntry {
  String? type;
  ChunkPayload? chunk;

  StreamEntry();

  factory StreamEntry.fromJson(Map<String, dynamic> json) {
    return StreamEntry()
      ..type = json['type'] as String?
      ..chunk = json['chunk'] != null
          ? ChunkPayload.fromJson(json['chunk'] as Map<String, dynamic>)
          : null;
  }
}

class ChunkPayload {
  String? type;
  String? text;
  ContentPart? block;

  ChunkPayload();

  factory ChunkPayload.fromJson(Map<String, dynamic> json) {
    return ChunkPayload()
      ..type = json['type'] as String?
      ..text = json['text'] as String?
      ..block = json['block'] != null
          ? ContentPart.fromJson(json['block'] as Map<String, dynamic>)
          : null;
  }
}

class AssistantChunkData {
  int? turn;
  int? step;
  ChunkPayload? chunk;

  AssistantChunkData();

  factory AssistantChunkData.fromJson(Map<String, dynamic> json) {
    return AssistantChunkData()
      ..turn = json['turn'] as int?
      ..step = json['step'] as int?
      ..chunk = json['chunk'] != null
          ? ChunkPayload.fromJson(json['chunk'] as Map<String, dynamic>)
          : null;
  }
}

class ToolCallData {
  int? turn;
  int? step;
  String? callId;
  String? name;
  String? arguments;

  ToolCallData();

  factory ToolCallData.fromJson(Map<String, dynamic> json) {
    return ToolCallData()
      ..turn = json['turn'] as int?
      ..step = json['step'] as int?
      ..callId = json['callId'] as String?
      ..name = json['name'] as String?
      ..arguments = json['arguments'] as String?;
  }
}

class ToolResultData {
  int? turn;
  int? step;
  MessageBody? message;
  ErrorBody? error;

  ToolResultData();

  factory ToolResultData.fromJson(Map<String, dynamic> json) {
    return ToolResultData()
      ..turn = json['turn'] as int?
      ..step = json['step'] as int?
      ..message = json['message'] != null
          ? MessageBody.fromJson(json['message'] as Map<String, dynamic>)
          : null
      ..error = json['error'] != null
          ? ErrorBody.fromJson(json['error'] as Map<String, dynamic>)
          : null;
  }
}

class ErrorBody {
  String? name;
  String? code;

  ErrorBody();

  factory ErrorBody.fromJson(Map<String, dynamic> json) {
    return ErrorBody()
      ..name = json['name'] as String?
      ..code = json['code'] as String?;
  }
}

// ---------------------------------------------------------------------------
// ChatKinds
// ---------------------------------------------------------------------------

class ChatKinds {
  ChatKinds._();

  static const String user = 'user';
  static const String assistant = 'assistant';
  static const String reasoning = 'reasoning';
  static const String tool = 'tool';
  // dsh 注入的上下文消息（如时间信息），默认收起。
  static const String context = 'context';
}

// ---------------------------------------------------------------------------
// ChatItem
// ---------------------------------------------------------------------------

class ChatItem {
  String key = '';
  String kind = ChatKinds.assistant;
  String text = '';
  int seq = 0;
  int turn = 0;
  int step = 0;
  String toolName = '';
  String toolArgs = '';
  String toolResult = '';
  bool streaming = false;
  bool expanded = false;
}

// ---------------------------------------------------------------------------
// 辅助函数
// ---------------------------------------------------------------------------

String _textOf(List<ContentPart>? parts) {
  if (parts == null) return '';
  final buffer = StringBuffer();
  for (final part in parts) {
    if (part.type == 'text' && part.text != null) buffer.write(part.text);
  }
  return buffer.toString();
}

/// 去掉 dsh 注入的 `<system-reminder>` 隐藏块（不是真实对话内容）。
String _stripSystemReminders(String text) {
  var out = text;
  const open = '<system-reminder>';
  const close = '</system-reminder>';
  var start = out.indexOf(open);
  while (start >= 0) {
    final end = out.indexOf(close, start);
    if (end < 0) {
      out = out.substring(0, start);
      break;
    }
    out = out.substring(0, start) + out.substring(end + close.length);
    start = out.indexOf(open);
  }
  return out.trim();
}

String _reasoningOf(List<ContentPart>? parts) {
  if (parts == null) return '';
  final buffer = StringBuffer();
  for (final part in parts) {
    if (part.type == 'reasoning' && part.text != null) buffer.write(part.text);
  }
  return buffer.toString();
}

int _num(int? value) => value ?? 0;

/// dsh-time-context 注入的时间上下文，不是用户真实输入。
bool _isTimeContext(String text) {
  return text.trimLeft().startsWith('Time sampled while preparing turn ');
}

// ---------------------------------------------------------------------------
// ChatReducer
// ---------------------------------------------------------------------------

class ChatReducer {
  final Set<int> _seen = <int>{};

  void reset() {
    _seen.clear();
  }

  /// 归约单条事件；返回 false 表示忽略（重复或无需渲染）。
  bool apply(List<ChatItem> items, SessionEventNode node) {
    if (node.type == 'assistant/chunk') return _applyChunk(items, node);
    if (_seen.contains(node.seq)) return false;
    _seen.add(node.seq);

    if (node.type == 'user/message') {
      final data = UserMessageData.fromJson(node.data);
      final text = _stripSystemReminders(_textOf(data.content));
      if (text.isEmpty) return false;
      final item = ChatItem()
        ..key = 'u-${node.seq}'
        ..kind = _isTimeContext(text) ? ChatKinds.context : ChatKinds.user
        ..text = text
        ..seq = node.seq;
      items.add(item);
      return true;
    }

    if (node.type == 'assistant/message') return _applyAssistantMessage(items, node);
    if (node.type == 'tool/call') return _applyToolCall(items, node);
    if (node.type == 'tool/result') return _applyToolResult(items, node);

    if (node.type == 'step/end' || node.type == 'turn/end') {
      _finishStreaming(items, -1);
      return false;
    }
    return false;
  }

  /// 历史加载后统一收尾，避免残留"生成中"光标。
  void finishAll(List<ChatItem> items) {
    for (final item in items) {
      item.streaming = false;
    }
  }

  // --- 私有方法 ---

  bool _applyChunk(List<ChatItem> items, SessionEventNode node) {
    final data = AssistantChunkData.fromJson(node.data);
    final chunk = data.chunk;
    if (chunk == null || chunk.text == null) return false;
    if (chunk.type != 'text-delta' && chunk.type != 'reasoning-delta') return false;

    final turn = _num(data.turn);
    final step = _num(data.step);
    final reasoning = chunk.type == 'reasoning-delta';
    ChatItem? target = reasoning
        ? _findReasoning(items, turn, step, true)
        : _findAssistant(items, turn, step, true);
    if (target == null) {
      target = ChatItem()
        ..key = '${reasoning ? 'r' : 'a'}-$turn-$step'
        ..kind = reasoning ? ChatKinds.reasoning : ChatKinds.assistant
        ..turn = turn
        ..step = step
        ..streaming = true
        ..seq = node.seq;
      items.add(target);
    }
    target.text += chunk.text!;
    target.seq = node.seq;
    return true;
  }

  bool _applyAssistantMessage(List<ChatItem> items, SessionEventNode node) {
    final data = AssistantMessageData.fromJson(node.data);
    final turn = _num(data.turn);
    final step = _num(data.step);
    var text = _stripSystemReminders(_textOf(data.message?.content));
    var reasoningText = _reasoningOf(data.message?.content);

    // V3 起增量被内嵌在 stream 中；历史回放时取 delta 拼接。
    if ((text.isEmpty || reasoningText.isEmpty) && data.stream != null) {
      var joinedText = '';
      var joinedReasoning = '';
      for (final entry in data.stream!) {
        if (entry.type != 'chunk' || entry.chunk == null) continue;
        if (entry.chunk!.type == 'text-delta' && entry.chunk!.text != null) {
          joinedText += entry.chunk!.text!;
        }
        if (entry.chunk!.type == 'reasoning-delta' && entry.chunk!.text != null) {
          joinedReasoning += entry.chunk!.text!;
        }
      }
      if (text.isEmpty) text = joinedText;
      if (reasoningText.isEmpty) reasoningText = joinedReasoning;
    }

    final changed = _upsertReasoning(items, turn, step, reasoningText, node.seq);

    final existing = _findAssistant(items, turn, step, false);
    if (existing != null) {
      if (text.isNotEmpty) existing.text = text;
      existing.streaming = false;
      existing.seq = node.seq;
      return true;
    }
    if (text.trim().isEmpty) return changed;

    final item = ChatItem()
      ..key = 'a-${node.seq}'
      ..kind = ChatKinds.assistant
      ..text = text
      ..turn = turn
      ..step = step
      ..seq = node.seq;
    items.add(item);
    return true;
  }

  /// 思考过程单独成块（默认收缩），不与正文混在一起。
  bool _upsertReasoning(
    List<ChatItem> items,
    int turn,
    int step,
    String text,
    int seq,
  ) {
    final existing = _findReasoning(items, turn, step, false);
    if (existing != null) {
      if (text.isNotEmpty) existing.text = text;
      existing.streaming = false;
      existing.seq = seq;
      return true;
    }
    if (text.trim().isEmpty) return false;

    final item = ChatItem()
      ..key = 'r-$seq'
      ..kind = ChatKinds.reasoning
      ..text = text
      ..turn = turn
      ..step = step
      ..seq = seq;
    items.add(item);
    return true;
  }

  bool _applyToolCall(List<ChatItem> items, SessionEventNode node) {
    final data = ToolCallData.fromJson(node.data);
    final item = ChatItem()
      ..key = 't-${node.seq}'
      ..kind = ChatKinds.tool
      ..turn = _num(data.turn)
      ..step = _num(data.step)
      ..seq = node.seq
      ..toolName = data.name ?? 'tool'
      ..toolArgs = data.arguments ?? '';
    items.add(item);
    return true;
  }

  bool _applyToolResult(List<ChatItem> items, SessionEventNode node) {
    final data = ToolResultData.fromJson(node.data);
    final turn = _num(data.turn);
    final step = _num(data.step);
    var result = _textOf(data.message?.content);
    if (data.error != null && result.isEmpty) {
      result = data.error!.code ?? '工具执行失败';
    }

    for (var index = items.length - 1; index >= 0; index--) {
      final item = items[index];
      if (item.kind != ChatKinds.tool) continue;
      if (item.turn != turn || item.step != step) continue;
      if (item.toolResult.isNotEmpty) continue;
      item.toolResult = result;
      return true;
    }

    final item = ChatItem()
      ..key = 't-${node.seq}'
      ..kind = ChatKinds.tool
      ..turn = turn
      ..step = step
      ..seq = node.seq
      ..toolName = '工具结果'
      ..toolResult = result;
    items.add(item);
    return true;
  }

  ChatItem? _findReasoning(
    List<ChatItem> items,
    int turn,
    int step,
    bool streamingOnly,
  ) {
    for (var index = items.length - 1; index >= 0; index--) {
      final item = items[index];
      if (item.kind != ChatKinds.reasoning) continue;
      if (item.turn != turn || item.step != step) continue;
      if (streamingOnly && !item.streaming) continue;
      return item;
    }
    return null;
  }

  ChatItem? _findAssistant(
    List<ChatItem> items,
    int turn,
    int step,
    bool streamingOnly,
  ) {
    for (var index = items.length - 1; index >= 0; index--) {
      final item = items[index];
      if (item.kind != ChatKinds.assistant) continue;
      if (item.turn != turn || item.step != step) continue;
      if (streamingOnly && !item.streaming) continue;
      return item;
    }
    return null;
  }

  void _finishStreaming(List<ChatItem> items, int turn) {
    for (final item in items) {
      if (item.kind != ChatKinds.assistant && item.kind != ChatKinds.reasoning) continue;
      if (turn >= 0 && item.turn != turn) continue;
      item.streaming = false;
    }
  }
}
