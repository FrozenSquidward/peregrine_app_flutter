/**
 * 会话 RPC 封装：只做参数组装与结果兜底，不持有状态。
 *
 * 对应 HarmonyOS: entry/src/main/ets/services/session-service.ets
 *
 * 所有方法都是静态，接受 [ConnectionService] 实例作为第一个参数。
 * ConnectionService 单例由上层（AppState / Provider）持有并传入。
 */

import '../network/connection_service.dart';
import '../network/protocol_constants.dart';
import '../network/protocol_models.dart' hide ungroupedWorkspaceId;

class SessionService {
  SessionService._();

  // ---------------------------------------------------------------------------
  // 会话生命周期
  // ---------------------------------------------------------------------------

  static Future<SessionCreateResult> create(
    ConnectionService connection,
    String workspaceId,
  ) async {
    final params = SessionCreateParams();
    if (workspaceId.isNotEmpty && workspaceId != ungroupedWorkspaceId) {
      params.workspaceId = workspaceId;
    }
    final raw = await connection.request(Methods.sessionCreate, params);
    return SessionCreateResult.fromJson(raw as Map<String, dynamic>);
  }

  static Future<SessionForkResult> fork(
    ConnectionService connection,
    String sessionId,
  ) async {
    final params = SessionForkParams()..sessionId = sessionId;
    final raw = await connection.request(Methods.sessionFork, params);
    return SessionForkResult.fromJson(raw as Map<String, dynamic>);
  }

  static Future<void> setPinned(
    ConnectionService connection,
    String sessionId,
    bool pinned,
  ) async {
    final params = SessionPinParams()
      ..sessionId = sessionId
      ..pinned = pinned;
    await connection.request(Methods.sessionPin, params);
  }

  static Future<void> setArchived(
    ConnectionService connection,
    String sessionId,
    bool archived,
  ) async {
    final params = SessionArchiveParams()
      ..sessionId = sessionId
      ..archived = archived;
    await connection.request(Methods.sessionArchive, params);
  }

  static Future<void> rename(
    ConnectionService connection,
    String sessionId,
    String title,
  ) async {
    final params = SessionRenameParams()
      ..sessionId = sessionId
      ..title = title;
    await connection.request(Methods.sessionRename, params);
  }

  static Future<void> cancel(
    ConnectionService connection,
    String sessionId,
  ) async {
    final params = SessionTargetParams()..sessionId = sessionId;
    await connection.request(Methods.sessionStop, params);
  }

  static Future<void> subscribe(
    ConnectionService connection,
    String sessionId,
  ) async {
    final params = SessionTargetParams()..sessionId = sessionId;
    await connection.request(Methods.sessionSubscribe, params);
  }

  static Future<void> unsubscribe(
    ConnectionService connection,
    String sessionId,
  ) async {
    final params = SessionTargetParams()..sessionId = sessionId;
    await connection.request(Methods.sessionUnsubscribe, params);
  }

  // ---------------------------------------------------------------------------
  // 历史与 Prompt
  // ---------------------------------------------------------------------------

  static Future<SessionHistoryResult> history(
    ConnectionService connection,
    String sessionId, {
    int? beforeSeq,
    int limit = 50,
  }) async {
    final params = SessionHistoryParams()
      ..sessionId = sessionId
      ..limit = limit;
    if (beforeSeq != null) params.beforeSeq = beforeSeq;
    final raw = await connection.request(Methods.sessionHistory, params);
    final result = SessionHistoryResult.fromJson(raw as Map<String, dynamic>);
    // 兜底：events 字段缺失时返回空列表，避免下游 NPE。
    if (result.events.isEmpty && raw['events'] == null) {
      return SessionHistoryResult(events: const [], hasMore: result.hasMore);
    }
    return result;
  }

  static Future<SessionPromptResult> prompt(
    ConnectionService connection,
    String sessionId,
    String workspaceId,
    String text, {
    List<PromptAttachment>? attachments,
  }) async {
    final params = SessionPromptParams()..text = text;
    if (sessionId.isNotEmpty) params.sessionId = sessionId;
    if (sessionId.isEmpty &&
        workspaceId.isNotEmpty &&
        workspaceId != ungroupedWorkspaceId) {
      params.workspaceId = workspaceId;
    }
    if (attachments != null && attachments.isNotEmpty) {
      params.attachments = attachments;
    }
    final raw = await connection.request(Methods.sessionPrompt, params);
    return SessionPromptResult.fromJson(raw as Map<String, dynamic>);
  }

  // ---------------------------------------------------------------------------
  // 模型
  // ---------------------------------------------------------------------------

  /// 模型目录与当前会话选择；用于输入区显示「当前模型 / 推理等级」。
  static Future<ModelsStateResult> modelsState(
    ConnectionService connection, {
    String sessionId = '',
  }) async {
    final params = ModelsStateParams();
    if (sessionId.isNotEmpty) params.sessionId = sessionId;
    final raw = await connection.request(Methods.modelsState, params);
    final result = ModelsStateResult.fromJson(raw as Map<String, dynamic>);
    // 兜底：models 字段缺失时返回空列表。
    if (result.models.isEmpty && raw['models'] == null) {
      return ModelsStateResult(
        defaultInfo: result.defaultInfo,
        selected: result.selected,
        models: const [],
      );
    }
    return result;
  }

  static Future<ModelsSelectResult> selectModel(
    ConnectionService connection,
    String sessionId,
    String provider,
    String model, {
    String reasoningEffort = '',
  }) async {
    final params = ModelsSelectParams()
      ..sessionId = sessionId
      ..provider = provider
      ..model = model;
    if (reasoningEffort.isNotEmpty) params.reasoningEffort = reasoningEffort;
    final raw = await connection.request(Methods.modelsSelect, params);
    return ModelsSelectResult.fromJson(raw as Map<String, dynamic>);
  }

  // ---------------------------------------------------------------------------
  // 权限
  // ---------------------------------------------------------------------------

  /// 权限预设目录与当前会话选择。
  static Future<PermissionsStateResult> permissions(
    ConnectionService connection, {
    String sessionId = '',
  }) async {
    final params = PermissionsStateParams();
    if (sessionId.isNotEmpty) params.sessionId = sessionId;
    final raw = await connection.request(Methods.sessionPermissions, params);
    final result = PermissionsStateResult.fromJson(raw as Map<String, dynamic>);
    // 兜底：options 字段缺失时返回空列表。
    if (result.options.isEmpty && raw['options'] == null) {
      return PermissionsStateResult(
        options: const [],
        defaultPreset: result.defaultPreset,
        current: result.current,
      );
    }
    return result;
  }

  static Future<String> setPermission(
    ConnectionService connection,
    String sessionId,
    String preset,
  ) async {
    final params = SessionPermissionParams()
      ..sessionId = sessionId
      ..preset = preset;
    final raw = await connection.request(Methods.sessionPermission, params);
    final result = SessionPermissionResult.fromJson(raw as Map<String, dynamic>);
    return result.current;
  }
}
