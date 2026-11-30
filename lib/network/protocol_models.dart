import 'dart:core';

// ---------------------------------------------------------------------------
// RpcError（继承 Exception）
// ---------------------------------------------------------------------------

class RpcError implements Exception {
  final String code;
  final String message;

  RpcError(this.code, this.message);

  @override
  String toString() => 'RpcError($code): $message';

  factory RpcError.fromJson(Map<String, dynamic> json) =>
      RpcError(json['code'] as String, json['message'] as String);

  Map<String, dynamic> toJson() => {
        'code': code,
        'message': message,
      };
}

// ---------------------------------------------------------------------------
// 空结果
// ---------------------------------------------------------------------------

/// 成功但无 result 时使用的空占位。
class EmptyResult {
  const EmptyResult();

  factory EmptyResult.fromJson(Map<String, dynamic> json) =>
      const EmptyResult();

  Map<String, dynamic> toJson() => const {};
}

class EmptyParams {
  const EmptyParams();

  factory EmptyParams.fromJson(Map<String, dynamic> json) =>
      const EmptyParams();

  Map<String, dynamic> toJson() => const {};
}

// ---------------------------------------------------------------------------
// 帧结构
// ---------------------------------------------------------------------------

class RpcRequestFrame {
  final String type;
  final int id;
  final String method;
  final Map<String, dynamic> params;

  RpcRequestFrame({
    required this.type,
    required this.id,
    required this.method,
    required this.params,
  });

  factory RpcRequestFrame.fromJson(Map<String, dynamic> json) =>
      RpcRequestFrame(
        type: json['type'] as String,
        id: (json['id'] as num).toInt(),
        method: json['method'] as String,
        params: (json['params'] as Map<String, dynamic>?) ?? const {},
      );

  Map<String, dynamic> toJson() => {
        'type': type,
        'id': id,
        'method': method,
        'params': params,
      };
}

class RpcErrorBody {
  final String code;
  final String message;

  RpcErrorBody({required this.code, required this.message});

  factory RpcErrorBody.fromJson(Map<String, dynamic> json) => RpcErrorBody(
        code: json['code'] as String,
        message: json['message'] as String,
      );

  Map<String, dynamic> toJson() => {
        'code': code,
        'message': message,
      };
}

/// 服务端返回的原始帧（宽松解析后按 type 分支）。
class RawFrame {
  final String type;
  final int? id;
  final bool? ok;
  final Map<String, dynamic>? result;
  final RpcErrorBody? error;
  final String? event;
  final Map<String, dynamic>? payload;

  RawFrame({
    required this.type,
    this.id,
    this.ok,
    this.result,
    this.error,
    this.event,
    this.payload,
  });

  factory RawFrame.fromJson(Map<String, dynamic> json) => RawFrame(
        type: json['type'] as String,
        id: json['id'] == null ? null : (json['id'] as num).toInt(),
        ok: json['ok'] as bool?,
        result: json['result'] as Map<String, dynamic>?,
        error: json['error'] == null
            ? null
            : RpcErrorBody.fromJson(json['error'] as Map<String, dynamic>),
        event: json['event'] as String?,
        payload: json['payload'] as Map<String, dynamic>?,
      );

  Map<String, dynamic> toJson() => {
        'type': type,
        'id': id,
        'ok': ok,
        'result': result,
        'error': error?.toJson(),
        'event': event,
        'payload': payload,
      };
}

// ---------------------------------------------------------------------------
// Hello
// ---------------------------------------------------------------------------

class HelloResult {
  final int protocolVersion;
  final String pcName;
  final bool paired;
  final String? pcVersion;
  final List<String>? capabilities;

  HelloResult({
    required this.protocolVersion,
    required this.pcName,
    required this.paired,
    this.pcVersion,
    this.capabilities,
  });

  factory HelloResult.fromJson(Map<String, dynamic> json) => HelloResult(
        protocolVersion: (json['protocolVersion'] as num).toInt(),
        pcName: json['pcName'] as String,
        paired: json['paired'] as bool,
        pcVersion: json['pcVersion'] as String?,
        capabilities: (json['capabilities'] as List<dynamic>?)
            ?.map((e) => e as String)
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'protocolVersion': protocolVersion,
        'pcName': pcName,
        'paired': paired,
        'pcVersion': pcVersion,
        'capabilities': capabilities,
      };
}

class HelloParams {
  int protocolVersion;
  String appVersion;
  String? deviceId;
  String? deviceToken;

  HelloParams({
    this.protocolVersion = 1,
    this.appVersion = '1.0.1',
    this.deviceId,
    this.deviceToken,
  });

  factory HelloParams.fromJson(Map<String, dynamic> json) => HelloParams(
        protocolVersion: (json['protocolVersion'] as num).toInt(),
        appVersion: json['appVersion'] as String? ?? '1.0.1',
        deviceId: json['deviceId'] as String?,
        deviceToken: json['deviceToken'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'protocolVersion': protocolVersion,
        'appVersion': appVersion,
        if (deviceId != null) 'deviceId': deviceId,
        if (deviceToken != null) 'deviceToken': deviceToken,
      };
}

// ---------------------------------------------------------------------------
// Pair
// ---------------------------------------------------------------------------

class PairRequestParams {
  String? pin;
  String? nonce;
  String deviceId;
  String deviceName;
  String publicKey;
  String? pushToken;
  String appVersion;

  PairRequestParams({
    this.pin,
    this.nonce,
    this.deviceId = '',
    this.deviceName = '',
    this.publicKey = '',
    this.pushToken,
    this.appVersion = '1.0.1',
  });

  factory PairRequestParams.fromJson(Map<String, dynamic> json) =>
      PairRequestParams(
        pin: json['pin'] as String?,
        nonce: json['nonce'] as String?,
        deviceId: json['deviceId'] as String? ?? '',
        deviceName: json['deviceName'] as String? ?? '',
        publicKey: json['publicKey'] as String? ?? '',
        pushToken: json['pushToken'] as String?,
        appVersion: json['appVersion'] as String? ?? '1.0.1',
      );

  Map<String, dynamic> toJson() => {
        if (pin != null) 'pin': pin,
        if (nonce != null) 'nonce': nonce,
        'deviceId': deviceId,
        'deviceName': deviceName,
        'publicKey': publicKey,
        if (pushToken != null) 'pushToken': pushToken,
        'appVersion': appVersion,
      };
}

class PairRevokeParams {
  String deviceId;

  PairRevokeParams({this.deviceId = ''});

  factory PairRevokeParams.fromJson(Map<String, dynamic> json) =>
      PairRevokeParams(deviceId: json['deviceId'] as String? ?? '');

  Map<String, dynamic> toJson() => {'deviceId': deviceId};
}

class PairResponse {
  final bool ok;
  final String deviceToken;
  final List<String> scopes;

  PairResponse({
    required this.ok,
    required this.deviceToken,
    required this.scopes,
  });

  factory PairResponse.fromJson(Map<String, dynamic> json) => PairResponse(
        ok: json['ok'] as bool,
        deviceToken: json['deviceToken'] as String,
        scopes: (json['scopes'] as List<dynamic>).map((e) => e as String).toList(),
      );

  Map<String, dynamic> toJson() => {
        'ok': ok,
        'deviceToken': deviceToken,
        'scopes': scopes,
      };
}

class PairQrPayload {
  final int v;
  final String nonce;
  final String endpoint;
  final String? pcName;

  PairQrPayload({
    required this.v,
    required this.nonce,
    required this.endpoint,
    this.pcName,
  });

  factory PairQrPayload.fromJson(Map<String, dynamic> json) => PairQrPayload(
        v: (json['v'] as num).toInt(),
        nonce: json['nonce'] as String,
        endpoint: json['endpoint'] as String,
        pcName: json['pcName'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'v': v,
        'nonce': nonce,
        'endpoint': endpoint,
        if (pcName != null) 'pcName': pcName,
      };
}

// ---------------------------------------------------------------------------
// Session
// ---------------------------------------------------------------------------

class SessionListParams {
  int? limit;
  String? cursor;
  String? workspaceId;

  SessionListParams({this.limit, this.cursor, this.workspaceId});

  factory SessionListParams.fromJson(Map<String, dynamic> json) =>
      SessionListParams(
        limit: json['limit'] == null ? null : (json['limit'] as num).toInt(),
        cursor: json['cursor'] as String?,
        workspaceId: json['workspaceId'] as String?,
      );

  Map<String, dynamic> toJson() => {
        if (limit != null) 'limit': limit,
        if (cursor != null) 'cursor': cursor,
        if (workspaceId != null) 'workspaceId': workspaceId,
      };
}

class SessionHistoryParams {
  String sessionId;
  int? beforeSeq;
  int? limit;

  SessionHistoryParams({this.sessionId = '', this.beforeSeq, this.limit});

  factory SessionHistoryParams.fromJson(Map<String, dynamic> json) =>
      SessionHistoryParams(
        sessionId: json['sessionId'] as String? ?? '',
        beforeSeq: json['beforeSeq'] == null
            ? null
            : (json['beforeSeq'] as num).toInt(),
        limit: json['limit'] == null ? null : (json['limit'] as num).toInt(),
      );

  Map<String, dynamic> toJson() => {
        'sessionId': sessionId,
        if (beforeSeq != null) 'beforeSeq': beforeSeq,
        if (limit != null) 'limit': limit,
      };
}

/// prompt 附件引用：path 是 PC 端暂存目录内的相对路径。
class PromptAttachment {
  String path;
  String name;
  String mimeType;

  PromptAttachment({
    this.path = '',
    this.name = '',
    this.mimeType = '',
  });

  factory PromptAttachment.fromJson(Map<String, dynamic> json) =>
      PromptAttachment(
        path: json['path'] as String? ?? '',
        name: json['name'] as String? ?? '',
        mimeType: json['mimeType'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'path': path,
        'name': name,
        'mimeType': mimeType,
      };
}

class SessionPromptParams {
  String? sessionId;
  String? workspaceId;
  String? requestId;
  String text;
  String mode;
  String? clientTimeZone;
  List<PromptAttachment>? attachments;

  SessionPromptParams({
    this.sessionId,
    this.workspaceId,
    this.requestId,
    this.text = '',
    this.mode = 'queue',
    this.clientTimeZone,
    this.attachments,
  });

  factory SessionPromptParams.fromJson(Map<String, dynamic> json) =>
      SessionPromptParams(
        sessionId: json['sessionId'] as String?,
        workspaceId: json['workspaceId'] as String?,
        requestId: json['requestId'] as String?,
        text: json['text'] as String? ?? '',
        mode: json['mode'] as String? ?? 'queue',
        clientTimeZone: json['clientTimeZone'] as String?,
        attachments: (json['attachments'] as List<dynamic>?)
            ?.map((e) =>
                PromptAttachment.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        if (sessionId != null) 'sessionId': sessionId,
        if (workspaceId != null) 'workspaceId': workspaceId,
        if (requestId != null) 'requestId': requestId,
        'text': text,
        'mode': mode,
        if (clientTimeZone != null) 'clientTimeZone': clientTimeZone,
        if (attachments != null)
          'attachments': attachments!.map((a) => a.toJson()).toList(),
      };
}

class SessionCreateParams {
  String? workspaceId;
  String? cwd;
  String? presetId;

  SessionCreateParams({this.workspaceId, this.cwd, this.presetId});

  factory SessionCreateParams.fromJson(Map<String, dynamic> json) =>
      SessionCreateParams(
        workspaceId: json['workspaceId'] as String?,
        cwd: json['cwd'] as String?,
        presetId: json['presetId'] as String?,
      );

  Map<String, dynamic> toJson() => {
        if (workspaceId != null) 'workspaceId': workspaceId,
        if (cwd != null) 'cwd': cwd,
        if (presetId != null) 'presetId': presetId,
      };
}

class SessionCreateResult {
  final String sessionId;

  SessionCreateResult({required this.sessionId});

  factory SessionCreateResult.fromJson(Map<String, dynamic> json) =>
      SessionCreateResult(sessionId: json['sessionId'] as String);

  Map<String, dynamic> toJson() => {'sessionId': sessionId};
}

class SessionTargetParams {
  String sessionId;

  SessionTargetParams({this.sessionId = ''});

  factory SessionTargetParams.fromJson(Map<String, dynamic> json) =>
      SessionTargetParams(sessionId: json['sessionId'] as String? ?? '');

  Map<String, dynamic> toJson() => {'sessionId': sessionId};
}

class SessionForkParams {
  String sessionId;
  int? atSeq;

  SessionForkParams({this.sessionId = '', this.atSeq});

  factory SessionForkParams.fromJson(Map<String, dynamic> json) =>
      SessionForkParams(
        sessionId: json['sessionId'] as String? ?? '',
        atSeq: json['atSeq'] == null ? null : (json['atSeq'] as num).toInt(),
      );

  Map<String, dynamic> toJson() => {
        'sessionId': sessionId,
        if (atSeq != null) 'atSeq': atSeq,
      };
}

class SessionForkResult {
  final String sessionId;

  SessionForkResult({required this.sessionId});

  factory SessionForkResult.fromJson(Map<String, dynamic> json) =>
      SessionForkResult(sessionId: json['sessionId'] as String);

  Map<String, dynamic> toJson() => {'sessionId': sessionId};
}

class SessionPinParams {
  String sessionId;
  bool pinned;

  SessionPinParams({this.sessionId = '', this.pinned = false});

  factory SessionPinParams.fromJson(Map<String, dynamic> json) =>
      SessionPinParams(
        sessionId: json['sessionId'] as String? ?? '',
        pinned: json['pinned'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'sessionId': sessionId,
        'pinned': pinned,
      };
}

class SessionArchiveParams {
  String sessionId;
  bool archived;

  SessionArchiveParams({this.sessionId = '', this.archived = false});

  factory SessionArchiveParams.fromJson(Map<String, dynamic> json) =>
      SessionArchiveParams(
        sessionId: json['sessionId'] as String? ?? '',
        archived: json['archived'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'sessionId': sessionId,
        'archived': archived,
      };
}

class SessionRenameParams {
  String sessionId;
  String title;

  SessionRenameParams({this.sessionId = '', this.title = ''});

  factory SessionRenameParams.fromJson(Map<String, dynamic> json) =>
      SessionRenameParams(
        sessionId: json['sessionId'] as String? ?? '',
        title: json['title'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'sessionId': sessionId,
        'title': title,
      };
}

/// 虚拟工作区 ID：dsh 侧栏「未分组」，即不属于任何已注册工作区的会话。
const String ungroupedWorkspaceId = '__ungrouped__';

class SessionMeta {
  final String sessionId;
  final String title;
  final String workspaceId;
  final int lastActivityAt;
  final String status;
  final int lastSeq;
  final bool pinned;
  final bool archived;

  SessionMeta({
    required this.sessionId,
    required this.title,
    required this.workspaceId,
    required this.lastActivityAt,
    required this.status,
    required this.lastSeq,
    required this.pinned,
    required this.archived,
  });

  factory SessionMeta.fromJson(Map<String, dynamic> json) => SessionMeta(
        sessionId: json['sessionId'] as String,
        title: json['title'] as String,
        workspaceId: json['workspaceId'] as String,
        lastActivityAt: (json['lastActivityAt'] as num).toInt(),
        status: json['status'] as String,
        lastSeq: (json['lastSeq'] as num).toInt(),
        pinned: json['pinned'] as bool,
        archived: json['archived'] as bool,
      );

  Map<String, dynamic> toJson() => {
        'sessionId': sessionId,
        'title': title,
        'workspaceId': workspaceId,
        'lastActivityAt': lastActivityAt,
        'status': status,
        'lastSeq': lastSeq,
        'pinned': pinned,
        'archived': archived,
      };
}

class SessionListResult {
  final List<SessionMeta> sessions;
  final String? nextCursor;

  SessionListResult({
    required this.sessions,
    required this.nextCursor,
  });

  factory SessionListResult.fromJson(Map<String, dynamic> json) =>
      SessionListResult(
        sessions: (json['sessions'] as List<dynamic>)
            .map((e) => SessionMeta.fromJson(e as Map<String, dynamic>))
            .toList(),
        nextCursor: json['nextCursor'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'sessions': sessions.map((s) => s.toJson()).toList(),
        'nextCursor': nextCursor,
      };
}

// ---------------------------------------------------------------------------
// Workspace
// ---------------------------------------------------------------------------

class Workspace {
  final String workspaceId;
  final String name;
  final int sessionCount;
  final String? rootPath;

  Workspace({
    required this.workspaceId,
    required this.name,
    required this.sessionCount,
    this.rootPath,
  });

  factory Workspace.fromJson(Map<String, dynamic> json) => Workspace(
        workspaceId: json['workspaceId'] as String,
        name: json['name'] as String,
        sessionCount: (json['sessionCount'] as num).toInt(),
        rootPath: json['rootPath'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'workspaceId': workspaceId,
        'name': name,
        'sessionCount': sessionCount,
        if (rootPath != null) 'rootPath': rootPath,
      };
}

class WorkspaceCreateParams {
  String path;
  String name;

  WorkspaceCreateParams({this.path = '', this.name = ''});

  factory WorkspaceCreateParams.fromJson(Map<String, dynamic> json) =>
      WorkspaceCreateParams(
        path: json['path'] as String? ?? '',
        name: json['name'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'path': path,
        'name': name,
      };
}

class WorkspaceCreateResult {
  final Workspace workspace;
  final bool created;

  WorkspaceCreateResult({required this.workspace, required this.created});

  factory WorkspaceCreateResult.fromJson(Map<String, dynamic> json) =>
      WorkspaceCreateResult(
        workspace:
            Workspace.fromJson(json['workspace'] as Map<String, dynamic>),
        created: json['created'] as bool,
      );

  Map<String, dynamic> toJson() => {
        'workspace': workspace.toJson(),
        'created': created,
      };
}

class WorkspaceRenameParams {
  String workspaceId;
  String name;

  WorkspaceRenameParams({this.workspaceId = '', this.name = ''});

  factory WorkspaceRenameParams.fromJson(Map<String, dynamic> json) =>
      WorkspaceRenameParams(
        workspaceId: json['workspaceId'] as String? ?? '',
        name: json['name'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'workspaceId': workspaceId,
        'name': name,
      };
}

class WorkspaceDeleteParams {
  String workspaceId;

  WorkspaceDeleteParams({this.workspaceId = ''});

  factory WorkspaceDeleteParams.fromJson(Map<String, dynamic> json) =>
      WorkspaceDeleteParams(
          workspaceId: json['workspaceId'] as String? ?? '');

  Map<String, dynamic> toJson() => {'workspaceId': workspaceId};
}

class WorkspaceListResult {
  final List<Workspace> workspaces;

  WorkspaceListResult({required this.workspaces});

  factory WorkspaceListResult.fromJson(Map<String, dynamic> json) =>
      WorkspaceListResult(
        workspaces: (json['workspaces'] as List<dynamic>)
            .map((e) => Workspace.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'workspaces': workspaces.map((w) => w.toJson()).toList(),
      };
}

// ---------------------------------------------------------------------------
// 会话输入附件暂存
// ---------------------------------------------------------------------------

class AttachmentBeginParams {
  String name;
  int size;
  String? mimeType;

  AttachmentBeginParams({this.name = '', this.size = 0, this.mimeType});

  factory AttachmentBeginParams.fromJson(Map<String, dynamic> json) =>
      AttachmentBeginParams(
        name: json['name'] as String? ?? '',
        size: (json['size'] as num?)?.toInt() ?? 0,
        mimeType: json['mimeType'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'size': size,
        if (mimeType != null) 'mimeType': mimeType,
      };
}

class AttachmentBeginResult {
  final String uploadId;
  final int chunkSize;
  final int expiresAt;

  AttachmentBeginResult({
    required this.uploadId,
    required this.chunkSize,
    required this.expiresAt,
  });

  factory AttachmentBeginResult.fromJson(Map<String, dynamic> json) =>
      AttachmentBeginResult(
        uploadId: json['uploadId'] as String,
        chunkSize: (json['chunkSize'] as num).toInt(),
        expiresAt: (json['expiresAt'] as num).toInt(),
      );

  Map<String, dynamic> toJson() => {
        'uploadId': uploadId,
        'chunkSize': chunkSize,
        'expiresAt': expiresAt,
      };
}

class AttachmentChunkParams {
  String uploadId;
  int index;
  String data;

  AttachmentChunkParams({this.uploadId = '', this.index = 0, this.data = ''});

  factory AttachmentChunkParams.fromJson(Map<String, dynamic> json) =>
      AttachmentChunkParams(
        uploadId: json['uploadId'] as String? ?? '',
        index: (json['index'] as num?)?.toInt() ?? 0,
        data: json['data'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'uploadId': uploadId,
        'index': index,
        'data': data,
      };
}

class AttachmentCommitParams {
  String uploadId;
  String checksum;

  AttachmentCommitParams({this.uploadId = '', this.checksum = ''});

  factory AttachmentCommitParams.fromJson(Map<String, dynamic> json) =>
      AttachmentCommitParams(
        uploadId: json['uploadId'] as String? ?? '',
        checksum: json['checksum'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'uploadId': uploadId,
        'checksum': checksum,
      };
}

class AttachmentCommitResult {
  final String attachmentId;
  final String path;

  AttachmentCommitResult({required this.attachmentId, required this.path});

  factory AttachmentCommitResult.fromJson(Map<String, dynamic> json) =>
      AttachmentCommitResult(
        attachmentId: json['attachmentId'] as String,
        path: json['path'] as String,
      );

  Map<String, dynamic> toJson() => {
        'attachmentId': attachmentId,
        'path': path,
      };
}

// ---------------------------------------------------------------------------
// 模型 / 推理等级
// ---------------------------------------------------------------------------

class ModelsStateParams {
  String? sessionId;

  ModelsStateParams({this.sessionId});

  factory ModelsStateParams.fromJson(Map<String, dynamic> json) =>
      ModelsStateParams(sessionId: json['sessionId'] as String?);

  Map<String, dynamic> toJson() => {
        if (sessionId != null) 'sessionId': sessionId,
      };
}

class ModelSelectionInfo {
  final String provider;
  final String model;
  final String? reasoningEffort;

  ModelSelectionInfo({
    required this.provider,
    required this.model,
    this.reasoningEffort,
  });

  factory ModelSelectionInfo.fromJson(Map<String, dynamic> json) =>
      ModelSelectionInfo(
        provider: json['provider'] as String,
        model: json['model'] as String,
        reasoningEffort: json['reasoningEffort'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'provider': provider,
        'model': model,
        if (reasoningEffort != null) 'reasoningEffort': reasoningEffort,
      };
}

class ReasoningEffortInfo {
  String id;
  String name;

  ReasoningEffortInfo({this.id = '', this.name = ''});

  factory ReasoningEffortInfo.fromJson(Map<String, dynamic> json) =>
      ReasoningEffortInfo(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
      };
}

class ModelOptionInfo {
  String provider;
  String providerName;
  String modelId;
  String name;
  List<ReasoningEffortInfo> reasoningEfforts;
  String? defaultEffort;

  ModelOptionInfo({
    this.provider = '',
    this.providerName = '',
    this.modelId = '',
    this.name = '',
    this.reasoningEfforts = const [],
    this.defaultEffort,
  });

  factory ModelOptionInfo.fromJson(Map<String, dynamic> json) =>
      ModelOptionInfo(
        provider: json['provider'] as String? ?? '',
        providerName: json['providerName'] as String? ?? '',
        modelId: json['modelId'] as String? ?? '',
        name: json['name'] as String? ?? '',
        reasoningEfforts: (json['reasoningEfforts'] as List<dynamic>?)
                ?.map((e) =>
                    ReasoningEffortInfo.fromJson(e as Map<String, dynamic>))
                .toList() ??
            const [],
        defaultEffort: json['defaultEffort'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'provider': provider,
        'providerName': providerName,
        'modelId': modelId,
        'name': name,
        'reasoningEfforts': reasoningEfforts.map((r) => r.toJson()).toList(),
        if (defaultEffort != null) 'defaultEffort': defaultEffort,
      };
}

class ModelsStateResult {
  final ModelSelectionInfo? defaultInfo;
  final ModelSelectionInfo? selected;
  final List<ModelOptionInfo> models;

  ModelsStateResult({
    required this.defaultInfo,
    required this.selected,
    required this.models,
  });

  factory ModelsStateResult.fromJson(Map<String, dynamic> json) {
    // ArkTS 里字段名是 'default'，Dart 是保留字，这里映射成 defaultInfo
    final def = json['default'];
    return ModelsStateResult(
      defaultInfo: def == null
          ? null
          : ModelSelectionInfo.fromJson(def as Map<String, dynamic>),
      selected: json['selected'] == null
          ? null
          : ModelSelectionInfo.fromJson(
              json['selected'] as Map<String, dynamic>),
      models: (json['models'] as List<dynamic>)
          .map((e) => ModelOptionInfo.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'default': defaultInfo?.toJson(),
        'selected': selected?.toJson(),
        'models': models.map((m) => m.toJson()).toList(),
      };
}

class ModelsSelectParams {
  String sessionId;
  String provider;
  String model;
  String? reasoningEffort;

  ModelsSelectParams({
    this.sessionId = '',
    this.provider = '',
    this.model = '',
    this.reasoningEffort,
  });

  factory ModelsSelectParams.fromJson(Map<String, dynamic> json) =>
      ModelsSelectParams(
        sessionId: json['sessionId'] as String? ?? '',
        provider: json['provider'] as String? ?? '',
        model: json['model'] as String? ?? '',
        reasoningEffort: json['reasoningEffort'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'sessionId': sessionId,
        'provider': provider,
        'model': model,
        if (reasoningEffort != null) 'reasoningEffort': reasoningEffort,
      };
}

class ModelsSelectResult {
  final ModelSelectionInfo selected;
  final String sessionId;

  ModelsSelectResult({required this.selected, required this.sessionId});

  factory ModelsSelectResult.fromJson(Map<String, dynamic> json) =>
      ModelsSelectResult(
        selected: ModelSelectionInfo.fromJson(
            json['selected'] as Map<String, dynamic>),
        sessionId: json['sessionId'] as String,
      );

  Map<String, dynamic> toJson() => {
        'selected': selected.toJson(),
        'sessionId': sessionId,
      };
}

class ModelsEmptyParams {
  const ModelsEmptyParams();

  factory ModelsEmptyParams.fromJson(Map<String, dynamic> json) =>
      const ModelsEmptyParams();

  Map<String, dynamic> toJson() => const {};
}

// ---------------------------------------------------------------------------
// 权限预设
// ---------------------------------------------------------------------------

class PermissionsStateParams {
  String? sessionId;

  PermissionsStateParams({this.sessionId});

  factory PermissionsStateParams.fromJson(Map<String, dynamic> json) =>
      PermissionsStateParams(sessionId: json['sessionId'] as String?);

  Map<String, dynamic> toJson() => {
        if (sessionId != null) 'sessionId': sessionId,
      };
}

class PermissionOptionInfo {
  final String value;
  final String name;
  final String? description;

  PermissionOptionInfo({
    required this.value,
    required this.name,
    this.description,
  });

  factory PermissionOptionInfo.fromJson(Map<String, dynamic> json) =>
      PermissionOptionInfo(
        value: json['value'] as String,
        name: json['name'] as String,
        description: json['description'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'value': value,
        'name': name,
        if (description != null) 'description': description,
      };
}

class PermissionsStateResult {
  final List<PermissionOptionInfo> options;
  final String defaultPreset;
  final String? current;

  PermissionsStateResult({
    required this.options,
    required this.defaultPreset,
    required this.current,
  });

  factory PermissionsStateResult.fromJson(Map<String, dynamic> json) =>
      PermissionsStateResult(
        options: (json['options'] as List<dynamic>)
            .map((e) =>
                PermissionOptionInfo.fromJson(e as Map<String, dynamic>))
            .toList(),
        defaultPreset: json['defaultPreset'] as String,
        current: json['current'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'options': options.map((o) => o.toJson()).toList(),
        'defaultPreset': defaultPreset,
        'current': current,
      };
}

class SessionPermissionParams {
  String sessionId;
  String preset;

  SessionPermissionParams({this.sessionId = '', this.preset = ''});

  factory SessionPermissionParams.fromJson(Map<String, dynamic> json) =>
      SessionPermissionParams(
        sessionId: json['sessionId'] as String? ?? '',
        preset: json['preset'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'sessionId': sessionId,
        'preset': preset,
      };
}

class SessionPermissionResult {
  final String current;

  SessionPermissionResult({required this.current});

  factory SessionPermissionResult.fromJson(Map<String, dynamic> json) =>
      SessionPermissionResult(current: json['current'] as String);

  Map<String, dynamic> toJson() => {'current': current};
}

// ---------------------------------------------------------------------------
// 文件与传输
// ---------------------------------------------------------------------------

class FsListParams {
  String? dir;
  String? cursor;
  String? workspaceId;

  FsListParams({this.dir, this.cursor, this.workspaceId});

  factory FsListParams.fromJson(Map<String, dynamic> json) => FsListParams(
        dir: json['dir'] as String?,
        cursor: json['cursor'] as String?,
        workspaceId: json['workspaceId'] as String?,
      );

  Map<String, dynamic> toJson() => {
        if (dir != null) 'dir': dir,
        if (cursor != null) 'cursor': cursor,
        if (workspaceId != null) 'workspaceId': workspaceId,
      };
}

class FsDirsParams {
  String path;

  FsDirsParams({this.path = ''});

  factory FsDirsParams.fromJson(Map<String, dynamic> json) =>
      FsDirsParams(path: json['path'] as String? ?? '');

  Map<String, dynamic> toJson() => {'path': path};
}

class FsReadParams {
  String path;
  String encoding;
  String? workspaceId;

  FsReadParams({this.path = '', this.encoding = 'text', this.workspaceId});

  factory FsReadParams.fromJson(Map<String, dynamic> json) => FsReadParams(
        path: json['path'] as String? ?? '',
        encoding: json['encoding'] as String? ?? 'text',
        workspaceId: json['workspaceId'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'path': path,
        'encoding': encoding,
        if (workspaceId != null) 'workspaceId': workspaceId,
      };
}

class FsDownloadParams {
  String path;
  int startChunk;
  String? fileId;
  String? workspaceId;

  FsDownloadParams({
    this.path = '',
    this.startChunk = 0,
    this.fileId,
    this.workspaceId,
  });

  factory FsDownloadParams.fromJson(Map<String, dynamic> json) =>
      FsDownloadParams(
        path: json['path'] as String? ?? '',
        startChunk: (json['startChunk'] as num?)?.toInt() ?? 0,
        fileId: json['fileId'] as String?,
        workspaceId: json['workspaceId'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'path': path,
        'startChunk': startChunk,
        if (fileId != null) 'fileId': fileId,
        if (workspaceId != null) 'workspaceId': workspaceId,
      };
}

class FilesSearchParams {
  String query;
  String? workspaceId;
  int? limit;

  FilesSearchParams({this.query = '', this.workspaceId, this.limit});

  factory FilesSearchParams.fromJson(Map<String, dynamic> json) =>
      FilesSearchParams(
        query: json['query'] as String? ?? '',
        workspaceId: json['workspaceId'] as String?,
        limit: json['limit'] == null ? null : (json['limit'] as num).toInt(),
      );

  Map<String, dynamic> toJson() => {
        'query': query,
        if (workspaceId != null) 'workspaceId': workspaceId,
        if (limit != null) 'limit': limit,
      };
}

/// 文件/目录节点（契约 §5.6）。
class FileNode {
  final String path;
  final String name;
  final String type;
  final int? size;
  final int mtime;
  final String mimeType;
  final String fileId;
  final String? workspaceId;

  FileNode({
    required this.path,
    required this.name,
    required this.type,
    this.size,
    required this.mtime,
    required this.mimeType,
    required this.fileId,
    this.workspaceId,
  });

  factory FileNode.fromJson(Map<String, dynamic> json) => FileNode(
        path: json['path'] as String,
        name: json['name'] as String,
        type: json['type'] as String,
        size: json['size'] == null ? null : (json['size'] as num).toInt(),
        mtime: (json['mtime'] as num).toInt(),
        mimeType: json['mimeType'] as String,
        fileId: json['fileId'] as String,
        workspaceId: json['workspaceId'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'path': path,
        'name': name,
        'type': type,
        if (size != null) 'size': size,
        'mtime': mtime,
        'mimeType': mimeType,
        'fileId': fileId,
        if (workspaceId != null) 'workspaceId': workspaceId,
      };
}

class FsListResult {
  final List<FileNode> nodes;
  final String? nextCursor;
  final bool truncated;

  FsListResult({
    required this.nodes,
    required this.nextCursor,
    required this.truncated,
  });

  factory FsListResult.fromJson(Map<String, dynamic> json) => FsListResult(
        nodes: (json['nodes'] as List<dynamic>)
            .map((e) => FileNode.fromJson(e as Map<String, dynamic>))
            .toList(),
        nextCursor: json['nextCursor'] as String?,
        truncated: json['truncated'] as bool,
      );

  Map<String, dynamic> toJson() => {
        'nodes': nodes.map((n) => n.toJson()).toList(),
        'nextCursor': nextCursor,
        'truncated': truncated,
      };
}

class FsDirsResult {
  final String current;
  final List<FileNode> dirs;

  FsDirsResult({required this.current, required this.dirs});

  factory FsDirsResult.fromJson(Map<String, dynamic> json) => FsDirsResult(
        current: json['current'] as String,
        dirs: (json['dirs'] as List<dynamic>)
            .map((e) => FileNode.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'current': current,
        'dirs': dirs.map((d) => d.toJson()).toList(),
      };
}

class FsReadResult {
  final String content;
  final int size;
  final int mtime;
  final String mimeType;

  FsReadResult({
    required this.content,
    required this.size,
    required this.mtime,
    required this.mimeType,
  });

  factory FsReadResult.fromJson(Map<String, dynamic> json) => FsReadResult(
        content: json['content'] as String,
        size: (json['size'] as num).toInt(),
        mtime: (json['mtime'] as num).toInt(),
        mimeType: json['mimeType'] as String,
      );

  Map<String, dynamic> toJson() => {
        'content': content,
        'size': size,
        'mtime': mtime,
        'mimeType': mimeType,
      };
}

/// 下载分块（契约 §5.9）；checksum 仅最后一块携带。
class FsChunk {
  final int chunkIndex;
  final int totalChunks;
  final String data;
  final int size;
  final String fileId;
  final String? checksum;

  FsChunk({
    required this.chunkIndex,
    required this.totalChunks,
    required this.data,
    required this.size,
    required this.fileId,
    this.checksum,
  });

  factory FsChunk.fromJson(Map<String, dynamic> json) => FsChunk(
        chunkIndex: (json['chunkIndex'] as num).toInt(),
        totalChunks: (json['totalChunks'] as num).toInt(),
        data: json['data'] as String,
        size: (json['size'] as num).toInt(),
        fileId: json['fileId'] as String,
        checksum: json['checksum'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'chunkIndex': chunkIndex,
        'totalChunks': totalChunks,
        'data': data,
        'size': size,
        'fileId': fileId,
        if (checksum != null) 'checksum': checksum,
      };
}

class FileMatch {
  final String path;
  final String name;
  final String type;

  FileMatch({required this.path, required this.name, required this.type});

  factory FileMatch.fromJson(Map<String, dynamic> json) => FileMatch(
        path: json['path'] as String,
        name: json['name'] as String,
        type: json['type'] as String,
      );

  Map<String, dynamic> toJson() => {
        'path': path,
        'name': name,
        'type': type,
      };
}

// ---------------------------------------------------------------------------
// 上传
// ---------------------------------------------------------------------------

class UploadBeginParams {
  String name;
  int size;
  String? dir;
  String? mimeType;
  String? workspaceId;

  UploadBeginParams({
    this.name = '',
    this.size = 0,
    this.dir,
    this.mimeType,
    this.workspaceId,
  });

  factory UploadBeginParams.fromJson(Map<String, dynamic> json) =>
      UploadBeginParams(
        name: json['name'] as String? ?? '',
        size: (json['size'] as num?)?.toInt() ?? 0,
        dir: json['dir'] as String?,
        mimeType: json['mimeType'] as String?,
        workspaceId: json['workspaceId'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'size': size,
        if (dir != null) 'dir': dir,
        if (mimeType != null) 'mimeType': mimeType,
        if (workspaceId != null) 'workspaceId': workspaceId,
      };
}

class UploadBeginResult {
  final String uploadId;
  final int chunkSize;
  final int expiresAt;

  UploadBeginResult({
    required this.uploadId,
    required this.chunkSize,
    required this.expiresAt,
  });

  factory UploadBeginResult.fromJson(Map<String, dynamic> json) =>
      UploadBeginResult(
        uploadId: json['uploadId'] as String,
        chunkSize: (json['chunkSize'] as num).toInt(),
        expiresAt: (json['expiresAt'] as num).toInt(),
      );

  Map<String, dynamic> toJson() => {
        'uploadId': uploadId,
        'chunkSize': chunkSize,
        'expiresAt': expiresAt,
      };
}

class UploadChunkParams {
  String uploadId;
  int index;
  String data;
  String? workspaceId;

  UploadChunkParams({
    this.uploadId = '',
    this.index = 0,
    this.data = '',
    this.workspaceId,
  });

  factory UploadChunkParams.fromJson(Map<String, dynamic> json) =>
      UploadChunkParams(
        uploadId: json['uploadId'] as String? ?? '',
        index: (json['index'] as num?)?.toInt() ?? 0,
        data: json['data'] as String? ?? '',
        workspaceId: json['workspaceId'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'uploadId': uploadId,
        'index': index,
        'data': data,
        if (workspaceId != null) 'workspaceId': workspaceId,
      };
}

class UploadChunkResult {
  final int received;

  UploadChunkResult({required this.received});

  factory UploadChunkResult.fromJson(Map<String, dynamic> json) =>
      UploadChunkResult(received: (json['received'] as num).toInt());

  Map<String, dynamic> toJson() => {'received': received};
}

class UploadEndParams {
  String uploadId;
  String checksum;
  String? workspaceId;

  UploadEndParams({
    this.uploadId = '',
    this.checksum = '',
    this.workspaceId,
  });

  factory UploadEndParams.fromJson(Map<String, dynamic> json) =>
      UploadEndParams(
        uploadId: json['uploadId'] as String? ?? '',
        checksum: json['checksum'] as String? ?? '',
        workspaceId: json['workspaceId'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'uploadId': uploadId,
        'checksum': checksum,
        if (workspaceId != null) 'workspaceId': workspaceId,
      };
}

class UploadEndResult {
  final String attachmentId;
  final String path;

  UploadEndResult({required this.attachmentId, required this.path});

  factory UploadEndResult.fromJson(Map<String, dynamic> json) =>
      UploadEndResult(
        attachmentId: json['attachmentId'] as String,
        path: json['path'] as String,
      );

  Map<String, dynamic> toJson() => {
        'attachmentId': attachmentId,
        'path': path,
      };
}

// ---------------------------------------------------------------------------
// 审批
// ---------------------------------------------------------------------------

/// 待审批（契约 §5.10）；args 已由 PC 脱敏。
class PendingApproval {
  final String approvalId;
  final String sessionId;
  final String toolName;
  final Map<String, dynamic> args;
  final String risk;
  final int requestedAt;
  final int expiresAt;

  PendingApproval({
    required this.approvalId,
    required this.sessionId,
    required this.toolName,
    required this.args,
    required this.risk,
    required this.requestedAt,
    required this.expiresAt,
  });

  factory PendingApproval.fromJson(Map<String, dynamic> json) =>
      PendingApproval(
        approvalId: json['approvalId'] as String,
        sessionId: json['sessionId'] as String,
        toolName: json['toolName'] as String,
        args: (json['args'] as Map<String, dynamic>?) ?? const {},
        risk: json['risk'] as String,
        requestedAt: (json['requestedAt'] as num).toInt(),
        expiresAt: (json['expiresAt'] as num).toInt(),
      );

  Map<String, dynamic> toJson() => {
        'approvalId': approvalId,
        'sessionId': sessionId,
        'toolName': toolName,
        'args': args,
        'risk': risk,
        'requestedAt': requestedAt,
        'expiresAt': expiresAt,
      };
}

/// 审批终态通知（契约 §6）。
class ApprovalResolved {
  final String approvalId;
  final String answer;
  final String by;

  ApprovalResolved({
    required this.approvalId,
    required this.answer,
    required this.by,
  });

  factory ApprovalResolved.fromJson(Map<String, dynamic> json) =>
      ApprovalResolved(
        approvalId: json['approvalId'] as String,
        answer: json['answer'] as String,
        by: json['by'] as String,
      );

  Map<String, dynamic> toJson() => {
        'approvalId': approvalId,
        'answer': answer,
        'by': by,
      };
}

class ApprovalAnswerParams {
  String approvalId;
  String answer;
  String? signature;
  int? issuedAt;
  String? scope;

  ApprovalAnswerParams({
    this.approvalId = '',
    this.answer = '',
    this.signature,
    this.issuedAt,
    this.scope,
  });

  factory ApprovalAnswerParams.fromJson(Map<String, dynamic> json) =>
      ApprovalAnswerParams(
        approvalId: json['approvalId'] as String? ?? '',
        answer: json['answer'] as String? ?? '',
        signature: json['signature'] as String?,
        issuedAt: json['issuedAt'] == null
            ? null
            : (json['issuedAt'] as num).toInt(),
        scope: json['scope'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'approvalId': approvalId,
        'answer': answer,
        if (signature != null) 'signature': signature,
        if (issuedAt != null) 'issuedAt': issuedAt,
        if (scope != null) 'scope': scope,
      };
}

/// 审批详情页入参。
class ApprovalOpenParam {
  String approvalId;
  bool prompt;

  ApprovalOpenParam({this.approvalId = '', this.prompt = false});

  factory ApprovalOpenParam.fromJson(Map<String, dynamic> json) =>
      ApprovalOpenParam(
        approvalId: json['approvalId'] as String? ?? '',
        prompt: json['prompt'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'approvalId': approvalId,
        'prompt': prompt,
      };
}

/// 预览页入参（NavDestination param）。
class FileOpenParam {
  String workspaceId;
  String path;
  String name;
  String mimeType;
  int size;
  int mtime;
  String fileId;
  String localPath;

  FileOpenParam({
    this.workspaceId = '',
    this.path = '',
    this.name = '',
    this.mimeType = '',
    this.size = 0,
    this.mtime = 0,
    this.fileId = '',
    this.localPath = '',
  });

  factory FileOpenParam.fromJson(Map<String, dynamic> json) => FileOpenParam(
        workspaceId: json['workspaceId'] as String? ?? '',
        path: json['path'] as String? ?? '',
        name: json['name'] as String? ?? '',
        mimeType: json['mimeType'] as String? ?? '',
        size: (json['size'] as num?)?.toInt() ?? 0,
        mtime: (json['mtime'] as num?)?.toInt() ?? 0,
        fileId: json['fileId'] as String? ?? '',
        localPath: json['localPath'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'workspaceId': workspaceId,
        'path': path,
        'name': name,
        'mimeType': mimeType,
        'size': size,
        'mtime': mtime,
        'fileId': fileId,
        'localPath': localPath,
      };
}

class SessionOpenParam {
  String sessionId;
  String title;

  SessionOpenParam({this.sessionId = '', this.title = ''});

  factory SessionOpenParam.fromJson(Map<String, dynamic> json) =>
      SessionOpenParam(
        sessionId: json['sessionId'] as String? ?? '',
        title: json['title'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'sessionId': sessionId,
        'title': title,
      };
}

// ---------------------------------------------------------------------------
// 会话事件
// ---------------------------------------------------------------------------

/// dsh 会话事件（已按会话序号排序）。
class SessionEventNode {
  final String type;
  final int seq;
  final int time;
  final Map<String, dynamic> data;

  SessionEventNode({
    required this.type,
    required this.seq,
    required this.time,
    required this.data,
  });

  factory SessionEventNode.fromJson(Map<String, dynamic> json) =>
      SessionEventNode(
        type: json['type'] as String,
        seq: (json['seq'] as num).toInt(),
        time: (json['time'] as num).toInt(),
        data: (json['data'] as Map<String, dynamic>?) ?? const {},
      );

  Map<String, dynamic> toJson() => {
        'type': type,
        'seq': seq,
        'time': time,
        'data': data,
      };
}

/// 通知 payload：notification:mobile/session.event。
class SessionEvent {
  final String sessionId;
  final int seq;
  final SessionEventNode node;

  SessionEvent({
    required this.sessionId,
    required this.seq,
    required this.node,
  });

  factory SessionEvent.fromJson(Map<String, dynamic> json) => SessionEvent(
        sessionId: json['sessionId'] as String,
        seq: (json['seq'] as num).toInt(),
        node: SessionEventNode.fromJson(json['node'] as Map<String, dynamic>),
      );

  Map<String, dynamic> toJson() => {
        'sessionId': sessionId,
        'seq': seq,
        'node': node.toJson(),
      };
}

class SessionHistoryResult {
  final List<SessionEventNode> events;
  final bool hasMore;

  SessionHistoryResult({required this.events, required this.hasMore});

  factory SessionHistoryResult.fromJson(Map<String, dynamic> json) =>
      SessionHistoryResult(
        events: (json['events'] as List<dynamic>)
            .map((e) =>
                SessionEventNode.fromJson(e as Map<String, dynamic>))
            .toList(),
        hasMore: json['hasMore'] as bool,
      );

  Map<String, dynamic> toJson() => {
        'events': events.map((e) => e.toJson()).toList(),
        'hasMore': hasMore,
      };
}

class SessionPromptResult {
  final String sessionId;
  final bool accepted;
  final bool created;

  SessionPromptResult({
    required this.sessionId,
    required this.accepted,
    required this.created,
  });

  factory SessionPromptResult.fromJson(Map<String, dynamic> json) =>
      SessionPromptResult(
        sessionId: json['sessionId'] as String,
        accepted: json['accepted'] as bool,
        created: json['created'] as bool,
      );

  Map<String, dynamic> toJson() => {
        'sessionId': sessionId,
        'accepted': accepted,
        'created': created,
      };
}

// ---------------------------------------------------------------------------
// 设置 / 模型 / 插件 / 预设 / 账号
// ---------------------------------------------------------------------------

/// 设置命名空间视图（mobile/settings.describe 与 update 的返回）。
class SettingsNamespace {
  final String ns;
  final bool writable;
  final int revision;
  final Map<String, dynamic>? value;
  final Map<String, dynamic>? schema;

  SettingsNamespace({
    required this.ns,
    required this.writable,
    required this.revision,
    required this.value,
    this.schema,
  });

  factory SettingsNamespace.fromJson(Map<String, dynamic> json) =>
      SettingsNamespace(
        ns: json['ns'] as String,
        writable: json['writable'] as bool,
        revision: (json['revision'] as num).toInt(),
        value: json['value'] as Map<String, dynamic>?,
        schema: json['schema'] as Map<String, dynamic>?,
      );

  Map<String, dynamic> toJson() => {
        'ns': ns,
        'writable': writable,
        'revision': revision,
        'value': value,
        'schema': schema,
      };
}

class SettingsDescribeResult {
  final bool writable;
  final List<SettingsNamespace> namespaces;

  SettingsDescribeResult({
    required this.writable,
    required this.namespaces,
  });

  factory SettingsDescribeResult.fromJson(Map<String, dynamic> json) =>
      SettingsDescribeResult(
        writable: json['writable'] as bool,
        namespaces: (json['namespaces'] as List<dynamic>)
            .map((e) =>
                SettingsNamespace.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'writable': writable,
        'namespaces': namespaces.map((n) => n.toJson()).toList(),
      };
}

class SettingsUpdateParams {
  String ns;
  Map<String, dynamic> patch;
  int? expectedRevision;

  SettingsUpdateParams({
    this.ns = '',
    this.patch = const {},
    this.expectedRevision,
  });

  factory SettingsUpdateParams.fromJson(Map<String, dynamic> json) =>
      SettingsUpdateParams(
        ns: json['ns'] as String? ?? '',
        patch: (json['patch'] as Map<String, dynamic>?) ?? const {},
        expectedRevision: json['expectedRevision'] == null
            ? null
            : (json['expectedRevision'] as num).toInt(),
      );

  Map<String, dynamic> toJson() => {
        'ns': ns,
        'patch': patch,
        if (expectedRevision != null) 'expectedRevision': expectedRevision,
      };
}

class ModelInfo {
  final String modelId;
  final String name;
  final bool available;

  ModelInfo({required this.modelId, required this.name, required this.available});

  factory ModelInfo.fromJson(Map<String, dynamic> json) => ModelInfo(
        modelId: json['modelId'] as String,
        name: json['name'] as String,
        available: json['available'] as bool,
      );

  Map<String, dynamic> toJson() => {
        'modelId': modelId,
        'name': name,
        'available': available,
      };
}

class ModelsListResult {
  final List<ModelInfo> items;

  ModelsListResult({required this.items});

  factory ModelsListResult.fromJson(Map<String, dynamic> json) =>
      ModelsListResult(
        items: (json['items'] as List<dynamic>)
            .map((e) => ModelInfo.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'items': items.map((i) => i.toJson()).toList(),
      };
}

class PresetInfo {
  final String presetId;
  final String name;
  final String description;
  bool active;

  PresetInfo({
    required this.presetId,
    required this.name,
    required this.description,
    required this.active,
  });

  factory PresetInfo.fromJson(Map<String, dynamic> json) => PresetInfo(
        presetId: json['presetId'] as String,
        name: json['name'] as String,
        description: json['description'] as String,
        active: json['active'] as bool,
      );

  Map<String, dynamic> toJson() => {
        'presetId': presetId,
        'name': name,
        'description': description,
        'active': active,
      };
}

class PresetsListResult {
  final List<PresetInfo> items;

  PresetsListResult({required this.items});

  factory PresetsListResult.fromJson(Map<String, dynamic> json) =>
      PresetsListResult(
        items: (json['items'] as List<dynamic>)
            .map((e) => PresetInfo.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'items': items.map((i) => i.toJson()).toList(),
      };
}

class PresetActivateParams {
  String presetId;

  PresetActivateParams({this.presetId = ''});

  factory PresetActivateParams.fromJson(Map<String, dynamic> json) =>
      PresetActivateParams(
          presetId: json['presetId'] as String? ?? '');

  Map<String, dynamic> toJson() => {'presetId': presetId};
}

class PluginInfo {
  final String pluginId;
  final String name;
  final String description;
  bool enabled;
  final bool experimental;
  final bool configurable;

  PluginInfo({
    required this.pluginId,
    required this.name,
    required this.description,
    required this.enabled,
    required this.experimental,
    required this.configurable,
  });

  factory PluginInfo.fromJson(Map<String, dynamic> json) => PluginInfo(
        pluginId: json['pluginId'] as String,
        name: json['name'] as String,
        description: json['description'] as String,
        enabled: json['enabled'] as bool,
        experimental: json['experimental'] as bool,
        configurable: json['configurable'] as bool,
      );

  Map<String, dynamic> toJson() => {
        'pluginId': pluginId,
        'name': name,
        'description': description,
        'enabled': enabled,
        'experimental': experimental,
        'configurable': configurable,
      };
}

class PluginsListResult {
  final List<PluginInfo> items;

  PluginsListResult({required this.items});

  factory PluginsListResult.fromJson(Map<String, dynamic> json) =>
      PluginsListResult(
        items: (json['items'] as List<dynamic>)
            .map((e) => PluginInfo.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'items': items.map((i) => i.toJson()).toList(),
      };
}

class PluginToggleParams {
  String pluginId;
  bool enabled;

  PluginToggleParams({this.pluginId = '', this.enabled = false});

  factory PluginToggleParams.fromJson(Map<String, dynamic> json) =>
      PluginToggleParams(
        pluginId: json['pluginId'] as String? ?? '',
        enabled: json['enabled'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'pluginId': pluginId,
        'enabled': enabled,
      };
}

class AccountInfo {
  final bool signedIn;
  final String status;
  final Map<String, dynamic>? links;
  final String? signInStatus;
  final int fetchedAt;

  AccountInfo({
    required this.signedIn,
    required this.status,
    required this.links,
    required this.signInStatus,
    required this.fetchedAt,
  });

  factory AccountInfo.fromJson(Map<String, dynamic> json) => AccountInfo(
        signedIn: json['signedIn'] as bool,
        status: json['status'] as String,
        links: json['links'] as Map<String, dynamic>?,
        signInStatus: json['signInStatus'] as String?,
        fetchedAt: (json['fetchedAt'] as num).toInt(),
      );

  Map<String, dynamic> toJson() => {
        'signedIn': signedIn,
        'status': status,
        'links': links,
        'signInStatus': signInStatus,
        'fetchedAt': fetchedAt,
      };
}

// ---------------------------------------------------------------------------
// 顶层函数：错误码 → 用户可读文案
// ---------------------------------------------------------------------------

/// 错误码 → 用户可读文案（附录 B 的精简版，按需扩展）。
String errorText(String code) {
  if (code == 'PAIR_NONCE_INVALID') return 'PIN 无效或已过期，请在 PC 端重新生成';
  if (code == 'AUTH_FAILED') return '配对凭据无效，请重新配对';
  if (code == 'DEVICE_REVOKED') return '该设备已被吊销，请重新配对';
  if (code == 'PROTOCOL_MISMATCH') return 'PC 端插件协议版本不兼容，请升级插件';
  if (code == 'NO_SCOPE') return '当前设备未授权该操作';
  if (code == 'OFFLINE') return '设备未连接';
  if (code == 'NETWORK') return '无法连接该地址，请确认 PC 端已启动';
  if (code == 'TIMEOUT') return '连接超时，请检查网络与地址';
  if (code == 'BAD_REQUEST') return '请求参数有误';
  if (code == 'METHOD_NOT_FOUND') return 'PC 端不支持该功能，请升级插件';
  if (code == 'OUT_OF_ROOT') return '该文件不在允许访问范围内';
  if (code == 'BINARY_FORBIDDEN') return '该文件类型不支持此操作';
  if (code == 'FILE_TOO_LARGE') return '文件超过大小限制';
  if (code == 'FILE_CHANGED') return '文件已更新，请重新下载';
  if (code == 'QUOTA_EXCEEDED') return '已超出今日上传配额';
  if (code == 'UPLOAD_NOT_FOUND') return '上传会话已失效，请重试';
  if (code == 'UPLOAD_REJECTED') return '上传内容被安全策略拒绝';
  if (code == 'CHECKSUM') return '文件校验失败，请重新下载';
  if (code == 'SESSION_BUSY') return '会话在 PC 端无响应，请重启 DeepSeek Harness 后重试';
  if (code == 'SERVICE_UNAVAILABLE') return 'PC 端未提供该设置能力';
  if (code == 'SETTINGS_READONLY') return '当前设备为只读，无法修改设置';
  if (code == 'SETTINGS_CONFLICT') return '设置已在 PC 端被修改，请重新加载';
  if (code == 'PLUGIN_NOT_FOUND') return '插件不存在或已卸载';
  if (code == 'ACCOUNT_UNAVAILABLE') return '账号服务不可用';
  return '操作失败，请稍后重试';
}
