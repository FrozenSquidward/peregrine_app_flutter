/// 手机端协议模型（与 PC 端契约对齐）。
/// 仅放常量、帧结构与数据模型，不放业务逻辑。
library;

// ---------------------------------------------------------------------------
// 协议与版本常量
// ---------------------------------------------------------------------------

/// 协议版本号（与 PC 端插件端-需求与接口契约对齐）。
const int protocolVersion = 1;

/// 子协议标识。
const String subprotocol = 'dsh-mobile.v1';

/// 手机端应用版本。
const String appVersion = '1.0.1';

// ---------------------------------------------------------------------------
// 超时 / 心跳 常量（毫秒）
// ---------------------------------------------------------------------------

/// Hello 握手超时。
const int helloTimeoutMs = 10000;

/// RPC 请求默认超时。
const int rpcTimeoutMs = 30000;

/// 心跳发送间隔。
const int heartbeatMs = 15000;

/// 配对 PIN 超时。
const int pairTimeoutMs = 15000;

// ---------------------------------------------------------------------------
// 虚拟工作区
// ---------------------------------------------------------------------------

/// 未分组工作区 ID：不属于任何已注册工作区的会话归属此虚拟 ID。
const String ungroupedWorkspaceId = '__ungrouped__';

// ---------------------------------------------------------------------------
// RPC 方法名（契约 §4）
// ---------------------------------------------------------------------------

/// RPC 方法名集合。
class Methods {
  Methods._();

  // --- 握手与连接 ---
  static const String hello = 'mobile/hello';
  static const String ping = 'mobile/ping';
  static const String pairRequest = 'mobile/pair.request';
  static const String pairRevoke = 'mobile/pair.revoke';
  static const String updatePushToken = 'mobile/device.updatePushToken';

  // --- 文件系统 ---
  static const String fsList = 'mobile/fs.list';
  static const String fsDirs = 'mobile/fs.dirs';
  static const String fsRead = 'mobile/fs.read';
  static const String fsDownload = 'mobile/fs.download';
  static const String workspaceFiles = 'mobile/workspace.files';
  static const String filesSearch = 'mobile/files.search';

  // --- 附件上传 ---
  static const String uploadBegin = 'mobile/attachment.upload.begin';
  static const String uploadChunk = 'mobile/attachment.upload.chunk';
  static const String uploadEnd = 'mobile/attachment.upload.end';

  // --- 会话输入附件暂存 ---
  static const String stageBegin = 'mobile/attachment.begin';
  static const String stageChunk = 'mobile/attachment.chunk';
  static const String stageCommit = 'mobile/attachment.commit';

  // --- 审批 ---
  static const String approvalAnswer = 'mobile/approval.answer';

  // --- 会话 ---
  static const String sessionList = 'mobile/session.list';
  static const String sessionHistory = 'mobile/session.history';
  static const String sessionCreate = 'mobile/session.create';
  static const String sessionPrompt = 'mobile/session.prompt';
  static const String sessionStop = 'mobile/session.cancel';
  static const String sessionRename = 'mobile/session.rename';
  static const String sessionFork = 'mobile/session.fork';
  static const String sessionPin = 'mobile/session.pin';
  static const String sessionArchive = 'mobile/session.archive';
  static const String sessionSubscribe = 'mobile/session.subscribe';
  static const String sessionUnsubscribe = 'mobile/session.unsubscribe';

  // --- 工作区 ---
  static const String workspaceList = 'mobile/workspace.list';
  static const String workspaceCreate = 'mobile/workspace.create';
  static const String workspaceRename = 'mobile/workspace.rename';
  static const String workspaceDelete = 'mobile/workspace.delete';

  // --- 设置 / 模型 / 权限 / 预设 / 插件 / 账号 ---
  static const String settingsDescribe = 'mobile/settings.describe';
  static const String settingsUpdate = 'mobile/settings.update';
  static const String modelsList = 'mobile/models.list';
  static const String modelsState = 'mobile/models.state';
  static const String modelsSelect = 'mobile/models.select';
  static const String sessionPermissions = 'mobile/session.permissions';
  static const String sessionPermission = 'mobile/session.permission';
  static const String presetsList = 'mobile/presets.list';
  static const String presetsActivate = 'mobile/presets.activate';
  static const String pluginsList = 'mobile/plugins.list';
  static const String pluginsToggle = 'mobile/plugins.toggle';
  static const String accountInfo = 'mobile/account.info';
}

// ---------------------------------------------------------------------------
// 通知事件名（契约 §6）
// ---------------------------------------------------------------------------

/// 通知事件名集合。
class Notifications {
  Notifications._();

  static const String deviceRevoked = 'notification:mobile/device.revoked';
  static const String approvalPending = 'notification:mobile/approval.pending';
  static const String approvalResolved = 'notification:mobile/approval.resolved';
  static const String sessionEvent = 'notification:mobile/session.event';
  static const String sessionStatus = 'notification:mobile/session.status';
  static const String settingsChanged = 'notification:mobile/settings.changed';
}

// ---------------------------------------------------------------------------
// 能力列表（契约 §4.3）
// ---------------------------------------------------------------------------

/// 能力字符串集合，用于 hello / 权限 / 功能开关。
class Capabilities {
  Capabilities._();

  static const String session = 'session';
  static const String sessionPrompt = 'session.prompt';
  static const String sessionManage = 'session.manage';
  static const String sessionSearch = 'session.search';
  static const String commands = 'commands';
  static const String workspace = 'workspace';
  static const String workspaceFiles = 'workspace.files';
  static const String filesSearch = 'files.search';
  static const String fs = 'fs';
  static const String approval = 'approval';
  static const String settings = 'settings';
  static const String models = 'models';
  static const String plugins = 'plugins';
  static const String agentPresets = 'agentPresets';
  static const String account = 'account';
  static const String upload = 'upload';
}
