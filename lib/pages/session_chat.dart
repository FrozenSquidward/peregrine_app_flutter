/// 会话聊天页：历史 + 实时事件 + 继续对话。
/// 对应 HarmonyOS: entry/src/main/ets/pages/SessionDetailPage.ets
library;
// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../common/log/logger.dart';
import '../common/theme/tokens.dart';
import '../common/util/file_kit.dart';
import '../main.dart' show connectionService;
import '../model/chat.dart';
import '../model/transfer.dart';
import '../network/connection_service.dart';
import '../network/protocol_constants.dart';
import '../network/protocol_models.dart';
import '../providers/app_state.dart';
import '../services/file_service.dart';
import '../services/session_service.dart';
import '../widgets/svg_icon.dart';

// ---------------------------------------------------------------------------
// DraftAttachment
// ---------------------------------------------------------------------------

/// 输入区待发送附件（尚未上传）。
class DraftAttachment {
  final String uri;
  final String name;
  final String mimeType;
  final int size;
  final bool isImage;

  DraftAttachment({
    required this.uri,
    required this.name,
    required this.mimeType,
    required this.size,
    required this.isImage,
  });
}

// ---------------------------------------------------------------------------
// SessionChat
// ---------------------------------------------------------------------------

class SessionChat extends StatefulWidget {
  final String sessionId;
  final String sessionTitle;
  final String workspaceName;
  final String workspaceId;
  final List<Workspace> workspaces;
  final VoidCallback onOpenDrawer;
  final VoidCallback onNewSession;
  final ValueChanged<String> onSessionCreated;
  final VoidCallback onAddDevice;
  final ValueChanged<Workspace> onSwitchWorkspace;

  const SessionChat({
    super.key,
    required this.sessionId,
    required this.sessionTitle,
    this.workspaceName = '未分组',
    this.workspaceId = '',
    this.workspaces = const [],
    required this.onOpenDrawer,
    required this.onNewSession,
    required this.onSessionCreated,
    required this.onAddDevice,
    required this.onSwitchWorkspace,
  });

  @override
  State<SessionChat> createState() => _SessionChatState();
}

class _SessionChatState extends State<SessionChat> with WidgetsBindingObserver {
  final ScrollController _scroller = ScrollController();
  final ChatReducer _reducer = ChatReducer();
  void Function()? _stopNotify;
  String _activeSessionId = '';
  bool _historyReady = false;
  final List<SessionEventNode> _pendingNodes = [];

  // --- 状态 ---
  final List<ChatItem> _items = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  final TextEditingController _draftController = TextEditingController();
  bool _sending = false;
  bool _running = false;
  String _runningSessionId = '';
  int _firstSeq = 0;

  final List<DraftAttachment> _attachments = [];
  bool _attachBusy = false;
  String _uploadLabel = '';

  // 模型 / 推理等级 / 权限
  final List<ModelOptionInfo> _models = [];
  String _modelLabel = 'DeepSeek';
  String _currentProvider = '';
  String _currentModel = '';
  String _currentEffort = '';
  final List<ReasoningEffortInfo> _reasoningOptions = [];
  final List<PermissionOptionInfo> _permissionOptions = [];
  String _currentPermission = '';

  // UI 面板
  String _sheetKind = '';
  bool _sheetVisible = false;
  bool _addMenuVisible = false;
  bool _workspacePickerVisible = false;
  final double _inputBarHeight = 180;
  bool _keyboardUp = false;
  String _pendingPermission = '';
  bool _connInitialized = false;
  String _lastConnState = '';
  OverlayEntry? _toastEntry;
  Timer? _toastTimer;
  bool _toastShowing = true;

  // --- 生命周期 ---

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _open();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final connState = context.read<AppState>().connState;
    if (!_connInitialized) {
      _connInitialized = true;
      _lastConnState = connState;
      return;
    }
    if (connState != _lastConnState) {
      final becameOnline = connState == ConnStates.online;
      _lastConnState = connState;
      if (becameOnline) {
        // 启动时连接可能尚未就绪，联网后重新同步 PC 端当前模型与权限。
        _loadModelState();
        _loadPermissionState();
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // 回到前台时重新拉取，保持与 PC 端选择一致。
      _loadModelState();
      _loadPermissionState();
    }
  }

  @override
  void didUpdateWidget(covariant SessionChat oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sessionId != widget.sessionId) {
      // 新会话发送后首个 prompt 会回传 sessionId，此时仍在流式输出，
      // 需要保留 running 状态，否则发送按钮会提前变回发送图标，无法终止回答。
      final keepRunning = _running && oldWidget.sessionId.isEmpty;
      _detach();
      _items.clear();
      _loading = true;
      _loadingMore = false;
      _hasMore = false;
      _firstSeq = 0;
      _draftController.clear();
      _attachments.clear();
      _attachBusy = false;
      _uploadLabel = '';
      _sheetVisible = false;
      _pendingPermission = '';
      _running = keepRunning;
      _runningSessionId = keepRunning ? _runningSessionId : '';
      _historyReady = false;
      _pendingNodes.clear();
      _reducer.reset();
      _open();
    }
  }

  @override
  void dispose() {
    _toastTimer?.cancel();
    _toastEntry?.remove();
    _toastEntry = null;
    WidgetsBinding.instance.removeObserver(this);
    _detach();
    _scroller.dispose();
    _draftController.dispose();
    super.dispose();
  }

  void _detach() {
    _stopNotify?.call();
    _stopNotify = null;
    if (_activeSessionId.isNotEmpty) {
      final staleId = _activeSessionId;
      _activeSessionId = '';
      SessionService.unsubscribe(connectionService, staleId).catchError((err) {
        Log.warn('SessionView', '退订失败: $err');
      });
    }
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final connState = appState.connState;

    return Scaffold(
      backgroundColor: Tokens.bgBase,
      // 外层 MainPage 的 Scaffold 已经处理键盘避让，内层再处理会导致重复上移，
      // 输入框上方的浮层（工作区选择）被推到可视区域之外而无法点击。
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          Column(
            children: [
              _buildHeader(),
              if (connState != ConnStates.online) _buildConnBanner(connState),
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _addMenuVisible = false;
                    });
                    _dismissKeyboard();
                  },
                  behavior: HitTestBehavior.translucent,
                  child: _loading
                      ? _buildLoading()
                      : _items.isEmpty
                          ? (widget.sessionId.isEmpty
                              ? _buildEmptyWelcome()
                              : _buildEmptyHint())
                          : _buildMessageList(),
                ),
              ),
              _buildInputBar(),
              if (_addMenuVisible) _buildAddPanel(),
            ],
          ),
          if (_workspacePickerVisible)
            Positioned.fill(
              child: Stack(
                children: [
                  GestureDetector(
                    onTap: () => setState(() => _workspacePickerVisible = false),
                    behavior: HitTestBehavior.opaque,
                    child: const SizedBox.expand(),
                  ),
                  _buildWorkspacePickerCard(),
                ],
              ),
            ),
          if (_sheetVisible)
            Positioned.fill(
              child: Stack(
                children: [
                  GestureDetector(
                    onTap: () => setState(() => _sheetVisible = false),
                    behavior: HitTestBehavior.opaque,
                    child: Container(color: Colors.black54),
                  ),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: _buildPickerSheet(),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Header
  // ---------------------------------------------------------------------------

  Widget _buildHeader() {
    return SafeArea(
      bottom: false,
      child: Container(
        width: double.infinity,
        height: 56,
        padding: const EdgeInsets.only(top: 4, left: 12, right: 12),
        color: Tokens.bgBase,
        child: Row(
        children: [
          SizedBox(
            width: 44,
            height: 44,
            child: IconButton(
              onPressed: () {
                _dismissKeyboard();
                widget.onOpenDrawer();
              },
              icon: SvgIcon(name: 'ic_nav_menu.svg', size: 22, color: Tokens.textPrimary),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
          ),
          Expanded(
            child: widget.sessionId.isNotEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      widget.sessionTitle.isNotEmpty ? widget.sessionTitle : '会话',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: Tokens.fontSizeBody,
                        fontWeight: FontWeight.w500,
                        color: Tokens.textPrimary,
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          SizedBox(
            width: 44,
            height: 44,
            child: IconButton(
              onPressed: () {
                _dismissKeyboard();
                widget.onNewSession();
              },
              icon: SvgIcon(name: 'ic_nav_add.svg', size: 22, color: Tokens.textPrimary),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
          ),
        ],
        ),
      ),
    );
  }

  Widget _buildConnBanner(String connState) {
    final text = connState == ConnStates.reconnecting
        ? '连接已断开，正在重连…'
        : '设备未连接';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: Tokens.pagePadding, vertical: 8),
      color: Tokens.warnSoft,
      child: Text(
        text,
        style: TextStyle(
          fontSize: Tokens.fontSizeCaption,
          color: Tokens.textPrimary,
        ),
      ),
    );
  }

  Widget _buildLoading() {
    return Center(
      child: GestureDetector(
        onTap: () {
          setState(() => _addMenuVisible = false);
          _dismissKeyboard();
        },
        child: SizedBox(
          width: 32,
          height: 32,
          child: CircularProgressIndicator(
            color: Tokens.brandPrimary,
            strokeWidth: 2.5,
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyHint() {
    return Center(
      child: Text(
        '还没有消息',
        style: TextStyle(
          fontSize: Tokens.fontSizeBodyS,
          color: Tokens.textTertiary,
        ),
      ),
    );
  }

  Widget _buildEmptyWelcome() {
    final appState = context.watch<AppState>();
    final connState = appState.connState;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(32),
            child: Image.asset(
              'assets/icons/icon-1024.png',
              width: 180,
              height: 180,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            '探索未至之境',
            style: TextStyle(
              fontSize: Tokens.fontSizeDisplay,
              fontWeight: FontWeight.bold,
              color: Tokens.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _welcomeSubtitle(),
            style: TextStyle(
              fontSize: Tokens.fontSizeBodyS,
              color: Tokens.textSecondary,
            ),
          ),
          if (connState != ConnStates.online) ...[
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: widget.onAddDevice,
              style: ElevatedButton.styleFrom(
                backgroundColor: Tokens.brandPrimary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              child: const Text(
                '添加设备',
                style: TextStyle(fontSize: Tokens.fontSizeBodyS),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Message List
  // ---------------------------------------------------------------------------

  Widget _buildMessageList() {
    return ListView.builder(
      controller: _scroller,
      padding: const EdgeInsets.symmetric(horizontal: Tokens.pagePadding),
      itemCount: (_hasMore ? 1 : 0) + _items.length,
      itemBuilder: (context, index) {
        if (_hasMore && index == 0) {
          return GestureDetector(
            onTap: _loadMore,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 12),
              alignment: Alignment.center,
              child: _loadingMore
                  ? SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        color: Tokens.brandPrimary,
                        strokeWidth: 2,
                      ),
                    )
                  : Text(
                      '加载更早消息',
                      style: TextStyle(
                        fontSize: Tokens.fontSizeCaption,
                        color: Tokens.brandPrimary,
                      ),
                    ),
            ),
          );
        }
        final item = _items[_hasMore ? index - 1 : index];
        return _buildMessageItem(item);
      },
    );
  }

  Widget _buildMessageItem(ChatItem item) {
    switch (item.kind) {
      case ChatKinds.user:
        return _buildUserBubble(item);
      case ChatKinds.context:
        return _buildContextCard(item);
      case ChatKinds.reasoning:
        return _buildReasoningCard(item);
      case ChatKinds.tool:
        return _buildToolCard(item);
      case ChatKinds.assistant:
      default:
        return _buildAssistantBubble(item);
    }
  }

  Widget _buildUserBubble(ChatItem item) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          const Spacer(),
          Flexible(
            flex: 0,
            child: Container(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.of(context).size.width * 0.84,
              ),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Tokens.brandSoft,
                borderRadius: BorderRadius.circular(Tokens.radiusCard),
              ),
              child: Text(
                item.text,
                style: TextStyle(
                  fontSize: _chatFontSize(),
                  color: Tokens.textPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAssistantBubble(ChatItem item) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      alignment: AlignmentDirectional.centerStart,
      child: GestureDetector(
        onLongPress: () {
          Clipboard.setData(ClipboardData(text: item.text));
          _toast('已复制');
        },
        child: Text(
          item.text + (item.streaming ? ' ▍' : ''),
          style: TextStyle(
            fontSize: _chatFontSize(),
            color: Tokens.textPrimary,
            height: (_chatFontSize() + 10) / _chatFontSize(),
          ),
        ),
      ),
    );
  }

  Widget _buildContextCard(ChatItem item) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Tokens.bgCard,
        borderRadius: BorderRadius.circular(Tokens.radiusCard),
      ),
      child: GestureDetector(
        onTap: () {
          item.expanded = !item.expanded;
          setState(() {
            _items; // 触发重建
          });
        },
        behavior: HitTestBehavior.opaque,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '时间上下文',
                  style: TextStyle(
                    fontSize: Tokens.fontSizeCaption,
                    color: Tokens.textTertiary,
                  ),
                ),
                const Spacer(),
                SvgIcon(
                  name: item.expanded ? 'ic_chevron_up.svg' : 'ic_chevron_down.svg',
                  size: 12,
                  color: Tokens.textTertiary,
                ),
              ],
            ),
            if (item.expanded) ...[
              const SizedBox(height: 8),
              SelectableText(
                item.text,
                style: TextStyle(
                  fontSize: Tokens.fontSizeMono,
                  fontFamily: 'monospace',
                  color: Tokens.textSecondary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildReasoningCard(ChatItem item) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Tokens.bgCard,
        borderRadius: BorderRadius.circular(Tokens.radiusCard),
      ),
      child: GestureDetector(
        onTap: () {
          item.expanded = !item.expanded;
          setState(() {});
        },
        behavior: HitTestBehavior.opaque,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  item.streaming ? '思考中…' : '思考过程',
                  style: TextStyle(
                    fontSize: Tokens.fontSizeCaption,
                    color: Tokens.textTertiary,
                  ),
                ),
                const Spacer(),
                SvgIcon(
                  name: item.expanded ? 'ic_chevron_up.svg' : 'ic_chevron_down.svg',
                  size: 12,
                  color: Tokens.textTertiary,
                ),
              ],
            ),
            if (item.expanded) ...[
              const SizedBox(height: 8),
              GestureDetector(
                onLongPress: () {
                  Clipboard.setData(ClipboardData(text: item.text));
                  _toast('已复制');
                },
                child: Text(
                  item.text.isNotEmpty ? item.text : '（无内容）',
                  style: TextStyle(
                    fontSize: Tokens.fontSizeBodyS,
                    color: Tokens.textSecondary,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildToolCard(ChatItem item) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Tokens.bgCard,
        borderRadius: BorderRadius.circular(Tokens.radiusCard),
      ),
      child: GestureDetector(
        onTap: () {
          item.expanded = !item.expanded;
          setState(() {});
        },
        behavior: HitTestBehavior.opaque,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.toolName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: Tokens.fontSizeCaption,
                      color: Tokens.textSecondary,
                    ),
                  ),
                ),
                Text(
                  item.toolResult.isNotEmpty ? '完成' : '运行中',
                  style: TextStyle(
                    fontSize: Tokens.fontSizeCaption,
                    color: item.toolResult.isNotEmpty
                        ? Tokens.stateOnline
                        : Tokens.stateInvalid,
                  ),
                ),
              ],
            ),
            if (item.expanded) ...[
              const SizedBox(height: 8),
              Text(
                item.toolArgs.isNotEmpty ? item.toolArgs : '（无参数）',
                style: TextStyle(
                  fontSize: Tokens.fontSizeMono,
                  fontFamily: 'monospace',
                  color: Tokens.textSecondary,
                ),
              ),
              if (item.toolResult.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  item.toolResult,
                  maxLines: 12,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: Tokens.fontSizeMono,
                    fontFamily: 'monospace',
                    color: Tokens.textTertiary,
                  ),
                ),
              ],
            ] else ...[
              const SizedBox(height: 6),
              Text(
                item.toolArgs.isNotEmpty ? item.toolArgs : '点击查看详情',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: Tokens.fontSizeCaption,
                  color: Tokens.textTertiary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Input Bar
  // ---------------------------------------------------------------------------

  Widget _buildInputBar() {
    return Container(
      margin: const EdgeInsets.symmetric(
        horizontal: Tokens.pagePadding,
        vertical: Tokens.pagePadding,
      ),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Tokens.bgInput,
        borderRadius: BorderRadius.circular(Tokens.radiusInput),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // workspace picker row
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              _keyboardUp = true;
              if (_addMenuVisible) setState(() => _addMenuVisible = false);
              _inputFocus.requestFocus();
            },
            child: Row(
              children: [
                GestureDetector(
                  onTap: () {
                    _dismissKeyboard();
                    _openWorkspacePicker();
                  },
                  child: Text(
                    '${widget.workspaceName} ▾',
                    style: TextStyle(
                      fontSize: Tokens.fontSizeBodyS,
                      color: Tokens.textSecondary,
                    ),
                  ),
                ),
                const Spacer(),
              ],
            ),
          ),
          // attachments
          if (_attachments.isNotEmpty) _buildAttachmentStrip(),
          // textarea
          TextField(
            controller: _draftController,
            minLines: 1,
            maxLines: 8,
            style: TextStyle(
              fontSize: _chatFontSize(),
              color: Tokens.textPrimary,
            ),
            decoration: InputDecoration(
              hintText: '输入消息，@ 文件或 / 命令',
              hintStyle: TextStyle(
                color: Tokens.textTertiary,
                fontSize: Tokens.fontSizeBody,
              ),
              filled: false,
              border: InputBorder.none,
              contentPadding: EdgeInsets.zero,
              isDense: true,
            ),
            onChanged: (_) => setState(() {}),
            onTap: () {
              _keyboardUp = true;
              if (_addMenuVisible) setState(() => _addMenuVisible = false);
            },
            focusNode: _inputFocus,
          ),
          // bottom row
          Row(
            children: [
              SizedBox(
                width: 32,
                height: 32,
                child: IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: _openAddMenu,
                  icon: SvgIcon(
                    name: 'ic_nav_add.svg',
                    size: 20,
                    color: Tokens.textSecondary,
                  ),
                ),
              ),
              if (_uploadLabel.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Text(
                    _uploadLabel,
                    style: TextStyle(
                      fontSize: Tokens.fontSizeCaption,
                      color: Tokens.textTertiary,
                    ),
                  ),
                ),
              const Spacer(),
              GestureDetector(
                onTap: _openModels,
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 160),
                  child: Text(
                    _modelLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: Tokens.fontSizeCaption,
                      color: Tokens.textSecondary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 28,
                height: 28,
                child: GestureDetector(
                  onTap: () {
                    if (_running) {
                      _stop();
                    } else {
                      _send();
                    }
                  },
                  child: Container(
                    decoration: BoxDecoration(
                      color: _canSend() || _running
                          ? Tokens.brandPrimary
                          : Tokens.bgElevated,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Center(
                      child: SvgIcon(
                        name: _running ? 'ic_stop.svg' : 'ic_send.svg',
                        size: 16,
                        color: _canSend() || _running
                            ? Colors.white
                            : Tokens.textTertiary,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  final FocusNode _inputFocus = FocusNode();

  Widget _buildAttachmentStrip() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      height: 32,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: _attachments.length,
        itemBuilder: (context, index) {
          final item = _attachments[index];
          return Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            margin: const EdgeInsets.only(right: 8),
            decoration: BoxDecoration(
              color: Tokens.bgElevated,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (item.isImage)
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      color: Tokens.bgCard,
                    ),
                    child: Icon(Icons.image, size: 16, color: Tokens.textSecondary),
                  ),
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: Tokens.fontSizeCaption,
                        color: Tokens.textSecondary,
                      ),
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () => _removeAttachment(index),
                  child: Padding(
                    padding: EdgeInsets.only(left: 8),
                    child: Text(
                      '×',
                      style: TextStyle(
                        fontSize: Tokens.fontSizeBodyS,
                        color: Tokens.textTertiary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildAddPanel() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(left: 12, right: 12, top: 10, bottom: 16),
      color: Tokens.bgBase,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              _buildAddMenuItem('拍照'),
              const SizedBox(width: 8),
              _buildAddMenuItem('相册'),
              const SizedBox(width: 8),
              _buildAddMenuItem('文件'),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _buildAddMenuItem('权限'),
              const SizedBox(width: 8),
              _buildAddMenuItem('模型'),
              if (_reasoningOptions.isNotEmpty) ...[
                const SizedBox(width: 8),
                _buildAddMenuItem('推理等级'),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAddMenuItem(String title) {
    return Expanded(
      child: GestureDetector(
        onTap: () => _chooseAddItem(title),
        child: Container(
          height: 56,
          decoration: BoxDecoration(
            color: Tokens.bgCard,
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: Text(
            title,
            style: TextStyle(
              fontSize: Tokens.fontSizeBodyS,
              color: Tokens.textPrimary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWorkspacePickerCard() {
    return Positioned(
      left: Tokens.pagePadding,
      bottom: _inputBarHeight + 8,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 220),
        padding: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(
          color: Tokens.bgCard,
          borderRadius: BorderRadius.circular(12),
          boxShadow: const [
            BoxShadow(
              color: Color(0x40000000),
              blurRadius: 16,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: widget.workspaces.map((item) {
            final isCurrent = item.workspaceId == widget.workspaceId;
            return GestureDetector(
              onTap: () {
                setState(() => _workspacePickerVisible = false);
                if (!isCurrent) widget.onSwitchWorkspace(item);
              },
              child: Container(
                width: 200,
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: Tokens.fontSizeBodyS,
                          color: Tokens.textPrimary,
                        ),
                      ),
                    ),
                    if (isCurrent)
                      Text(
                        '✓',
                        style: TextStyle(
                          fontSize: Tokens.fontSizeBodyS,
                          color: Tokens.brandPrimary,
                        ),
                      ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildPickerSheet() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(top: 16, bottom: 28),
      decoration: BoxDecoration(
        color: Tokens.bgCard,
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              _sheetTitle(),
              style: TextStyle(
                fontSize: Tokens.fontSizeBody,
                fontWeight: FontWeight.w500,
                color: Tokens.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 420),
            child: ListView.builder(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              itemCount: _sheetItemCount(),
              itemBuilder: (context, index) => ColoredBox(
                color: index.isOdd ? Tokens.bgInput : Colors.transparent,
                child: _buildSheetItem(index),
              ),
            ),
          ),
        ],
      ),
    );
  }

  int _sheetItemCount() {
    if (_sheetKind == 'model') return _models.length;
    if (_sheetKind == 'reasoning') return _reasoningOptions.length;
    if (_sheetKind == 'permission') return _permissionOptions.length;
    return 0;
  }

  Widget _buildSheetItem(int index) {
    if (_sheetKind == 'model') {
      final model = _models[index];
      final isSelected =
          _currentProvider == model.provider && _currentModel == model.modelId;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _chooseModel(model),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          height: 52,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      model.name,
                      style: TextStyle(
                        fontSize: Tokens.fontSizeBodyS,
                        color: Tokens.textPrimary,
                      ),
                    ),
                    if (model.providerName.isNotEmpty)
                      Text(
                        model.providerName,
                        style: TextStyle(
                          fontSize: Tokens.fontSizeCaption,
                          color: Tokens.textTertiary,
                        ),
                      ),
                  ],
                ),
              ),
              if (isSelected)
                Text(
                  '✓',
                  style: TextStyle(
                    fontSize: Tokens.fontSizeBody,
                    color: Tokens.brandPrimary,
                  ),
                ),
            ],
          ),
        ),
      );
    }
    if (_sheetKind == 'reasoning') {
      final option = _reasoningOptions[index];
      final isSelected = _currentEffort == option.id;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _chooseReasoning(option),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          height: 52,
          child: Row(
            children: [
              Text(
                option.name,
                style: TextStyle(
                  fontSize: Tokens.fontSizeBodyS,
                  color: Tokens.textPrimary,
                ),
              ),
              const Spacer(),
              if (isSelected)
                Text(
                  '✓',
                  style: TextStyle(
                    fontSize: Tokens.fontSizeBody,
                    color: Tokens.brandPrimary,
                  ),
                ),
            ],
          ),
        ),
      );
    }
    if (_sheetKind == 'permission') {
      final option = _permissionOptions[index];
      final isSelected = _currentPermission == option.value;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _choosePermission(option),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          height: 52,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _permissionName(option.value, option.name),
                      style: TextStyle(
                        fontSize: Tokens.fontSizeBodyS,
                        color: Tokens.textPrimary,
                      ),
                    ),
                    if (option.description != null && option.description!.isNotEmpty)
                      Text(
                        option.description!,
                        style: TextStyle(
                          fontSize: Tokens.fontSizeCaption,
                          color: Tokens.textTertiary,
                        ),
                      ),
                  ],
                ),
              ),
              if (isSelected)
                Text(
                  '✓',
                  style: TextStyle(
                    fontSize: Tokens.fontSizeBody,
                    color: Tokens.brandPrimary,
                  ),
                ),
            ],
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  void _chooseAddItem(String title) {
    setState(() => _addMenuVisible = false);
    if (title == '拍照') {
      _takePhoto();
      return;
    }
    if (title == '相册') {
      _pickImages();
      return;
    }
    if (title == '文件') {
      _pickFiles();
      return;
    }
    if (title == '权限') {
      _openPermissions();
      return;
    }
    if (title == '模型') {
      _openModels();
      return;
    }
    if (title == '推理等级') {
      _openReasoning();
    }
  }

  // ---------------- 附件选择 ----------------

  static const int _maxInputImages = 9;
  static const int _maxUploadBytes = 20 * 1024 * 1024;

  int _imageCount() => _attachments.where((a) => a.isImage).length;

  Future<void> _takePhoto() async {
    if (!connectionService.isOnline()) {
      _toast('设备未连接');
      return;
    }
    if (_imageCount() >= _maxInputImages) {
      _toast('最多添加 9 张图片');
      return;
    }
    try {
      final picker = ImagePicker();
      final shot = await picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 92,
      );
      if (shot != null) await _addPaths([shot.path], true);
    } catch (e) {
      Log.warn('SessionView', '拍照失败: $e');
      _toast('拍照失败');
    }
  }

  Future<void> _pickImages() async {
    if (!connectionService.isOnline()) {
      _toast('设备未连接');
      return;
    }
    final remaining = _maxInputImages - _imageCount();
    if (remaining <= 0) {
      _toast('最多添加 9 张图片');
      return;
    }
    try {
      final picker = ImagePicker();
      final shots = await picker.pickMultiImage(limit: remaining);
      await _addPaths(shots.map((x) => x.path).toList(), true);
    } catch (e) {
      Log.warn('SessionView', '相册选择失败: $e');
    }
  }

  Future<void> _pickFiles() async {
    if (!connectionService.isOnline()) {
      _toast('设备未连接');
      return;
    }
    try {
      final result = await FilePicker.platform.pickFiles(allowMultiple: true);
      final paths = result?.files
              .map((f) => f.path)
              .whereType<String>()
              .toList() ??
          const <String>[];
      await _addPaths(paths, false);
    } catch (e) {
      Log.warn('SessionView', '文件选择失败: $e');
    }
  }

  /// 统一校验：单文件 ≤20MB、图片 ≤9 张。
  Future<void> _addPaths(List<String> paths, bool isImage) async {
    if (paths.isEmpty) return;
    final accepted = <DraftAttachment>[];
    var imageCount = _imageCount();
    var oversized = false;
    var overImages = false;
    for (final path in paths) {
      int size;
      try {
        size = await File(path).length();
      } catch (_) {
        Log.warn('SessionView', '读取附件大小失败');
        continue;
      }
      if (size > _maxUploadBytes) {
        oversized = true;
        continue;
      }
      if (isImage) {
        if (imageCount >= _maxInputImages) {
          overImages = true;
          continue;
        }
        imageCount++;
      }
      final name = FileKit.nameFromPath(path);
      var mimeType = FileKit.mimeOf(name);
      if (isImage && !mimeType.startsWith('image/')) mimeType = 'image/jpeg';
      accepted.add(DraftAttachment(
        uri: path,
        name: name,
        mimeType: mimeType,
        size: size,
        isImage: isImage,
      ));
    }
    if (!mounted) return;
    if (accepted.isNotEmpty) {
      setState(() => _attachments.addAll(accepted));
    }
    if (oversized) {
      _toast('已跳过超过 20MB 的文件');
    } else if (overImages) {
      _toast('图片最多 9 张');
    }
  }

  void _openAddMenu() {
    if (_addMenuVisible) {
      setState(() => _addMenuVisible = false);
      return;
    }
    if (_keyboardUp) {
      _keyboardUp = false;
      _dismissKeyboard();
      Future.delayed(const Duration(milliseconds: 280), () {
        if (mounted) setState(() => _addMenuVisible = true);
      });
      return;
    }
    setState(() => _addMenuVisible = true);
  }

  void _openWorkspacePicker() {
    if (widget.workspaces.isEmpty) {
      _toast('暂无可用工作区');
      return;
    }
    setState(() {
      _addMenuVisible = false;
      _workspacePickerVisible = !_workspacePickerVisible;
    });
  }

  void _openModels() {
    if (!connectionService.isOnline()) {
      _toast('设备未连接');
      return;
    }
    setState(() {
      _sheetKind = 'model';
      _sheetVisible = true;
    });
    _loadModelState();
  }

  void _openReasoning() {
    if (_reasoningOptions.isEmpty) {
      _toast('当前模型没有可调推理等级');
      return;
    }
    setState(() {
      _sheetKind = 'reasoning';
      _sheetVisible = true;
    });
  }

  void _openPermissions() {
    if (!connectionService.isOnline()) {
      _toast('设备未连接');
      return;
    }
    setState(() {
      _sheetKind = 'permission';
      _sheetVisible = true;
    });
    _loadPermissionState();
  }

  Future<void> _chooseModel(ModelOptionInfo model) async {
    setState(() => _sheetVisible = false);
    try {
      var effort = '';
      for (final option in model.reasoningEfforts) {
        if (option.id == _currentEffort) effort = option.id;
      }
      if (effort.isEmpty && model.defaultEffort != null) effort = model.defaultEffort!;
      final result = await SessionService.selectModel(
        connectionService,
        widget.sessionId,
        model.provider,
        model.modelId,
        reasoningEffort: effort,
      );
      _applySelection(result.selected);
    } catch (err) {
      _toastError(err);
    }
  }

  Future<void> _chooseReasoning(ReasoningEffortInfo option) async {
    setState(() => _sheetVisible = false);
    if (_currentProvider.isEmpty || _currentModel.isEmpty) return;
    try {
      final result = await SessionService.selectModel(
        connectionService,
        widget.sessionId,
        _currentProvider,
        _currentModel,
        reasoningEffort: option.id,
      );
      _applySelection(result.selected);
      _toast('推理等级：${option.name}');
    } catch (err) {
      _toastError(err);
    }
  }

  Future<bool> _confirmDangerAccess() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('开启完全访问？'),
        content: const Text(
          '完全访问下 Agent 可读写工作区外的任意文件，并执行不受限的命令，一旦误操作可能损坏系统。仅在完全信任当前任务时开启。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Tokens.stateDanger),
            child: const Text('仍然开启'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _choosePermission(PermissionOptionInfo option) async {
    setState(() => _sheetVisible = false);
    if (option.value == 'danger-full-access' && option.value != _currentPermission) {
      final confirmed = await _confirmDangerAccess();
      if (!confirmed) return;
    }
    if (widget.sessionId.isEmpty) {
      setState(() {
        _currentPermission = option.value;
        _pendingPermission = option.value;
      });
      _toast('权限：${option.name}（新会话生效）');
      return;
    }
    try {
      final current = await SessionService.setPermission(
        connectionService,
        widget.sessionId,
        option.value,
      );
      setState(() => _currentPermission = current);
      _toast('权限：${option.name}');
    } catch (err) {
      _toastError(err);
    }
  }

  void _removeAttachment(int index) {
    setState(() {
      _attachments.removeAt(index);
    });
  }

  Future<void> _send() async {
    if (!_canSend()) return;
    final text = _draftController.text.trim();
    final drafts = List<DraftAttachment>.from(_attachments);
    _draftController.clear();
    setState(() {
      _attachments.clear();
    });

    final local = ChatItem()
      ..key = 'local-${DateTime.now().millisecondsSinceEpoch}'
      ..kind = ChatKinds.user
      ..text = text.isNotEmpty ? text : '[${drafts.length} 个附件]';
    setState(() {
      _items.add(local);
      _sending = true;
      _running = true;
      _runningSessionId = '';
    });
    _scrollToBottom();

    try {
      var sessionId = widget.sessionId;
      if (sessionId.isEmpty && _pendingPermission.isNotEmpty) {
        final created = await SessionService.create(connectionService, widget.workspaceId);
        sessionId = created.sessionId;
        try {
          await SessionService.setPermission(
            connectionService,
            sessionId,
            _pendingPermission,
          );
        } catch (err) {
          Log.warn('SessionDetail', '权限应用失败: $err');
        }
      }
      List<PromptAttachment> staged = [];
      if (drafts.isNotEmpty) {
        setState(() => _attachBusy = true);
        staged = await _uploadAttachments(drafts);
        setState(() => _attachBusy = false);
      }
      final result = await SessionService.prompt(
        connectionService,
        sessionId,
        widget.workspaceId,
        text,
        attachments: staged,
      );
      _runningSessionId =
          result.sessionId.isNotEmpty ? result.sessionId : sessionId;
      if (widget.sessionId.isEmpty) {
        widget.onSessionCreated(result.sessionId);
      }
      setState(() => _pendingPermission = '');
    } catch (err) {
      setState(() {
        _attachBusy = false;
        _uploadLabel = '';
        _sending = false;
        _running = false;
        _runningSessionId = '';
        _items.removeWhere((item) => item.key == local.key);
      });
      if (_draftController.text.isEmpty) _draftController.text = text;
      setState(() {
        _attachments.insertAll(0, drafts);
      });
      _toastError(err);
      Log.warn('SessionDetail', '发送失败: $err');
      return;
    }
    setState(() => _sending = false);
  }

  Future<void> _stop() async {
    if (!_running) return;
    final sessionId =
        _runningSessionId.isNotEmpty ? _runningSessionId : widget.sessionId;
    if (sessionId.isEmpty) {
      _toast('会话创建中，请稍候');
      return;
    }
    try {
      await SessionService.cancel(connectionService, sessionId);
      setState(() {
        _running = false;
        _runningSessionId = '';
      });
    } catch (err) {
      _toastError(err);
    }
  }

  Future<List<PromptAttachment>> _uploadAttachments(List<DraftAttachment> drafts) async {
    final staged = <PromptAttachment>[];
    final signal = TransferSignal();
    for (var index = 0; index < drafts.length; index++) {
      final draft = drafts[index];
      setState(() => _uploadLabel = '上传中 ${index + 1}/${drafts.length}');
      final attachment = await FileService.stage(
        connectionService,
        path: draft.uri,
        onProgress: (progress) {
          if (!mounted) return;
          setState(() {
            _uploadLabel = '上传中 ${index + 1}/${drafts.length} · ${progress.percent()}%';
          });
        },
        signal: signal,
      );
      staged.add(attachment);
    }
    setState(() => _uploadLabel = '');
    return staged;
  }

  // ---------------------------------------------------------------------------
  // Open / detach / notification / history
  // ---------------------------------------------------------------------------

  void _open() {
    _loadModelState();
    _loadPermissionState();
    if (widget.sessionId.isEmpty) {
      setState(() => _loading = false);
      return;
    }
    _activeSessionId = widget.sessionId;
    _stopNotify = connectionService.onNotification((event, payload) {
      _onNotification(event, payload);
    });
    SessionService.subscribe(connectionService, widget.sessionId).catchError((err) {
      Log.warn('SessionDetail', '订阅会话失败: $err');
    });
    _loadHistory();
  }

  void _onNotification(String event, Object payload) {
    if (event != Notifications.sessionEvent) return;
    SessionEvent ev;
    try {
      final map = payload is Map<String, dynamic> ? payload : (payload as dynamic).toJson();
      ev = SessionEvent.fromJson(map);
    } catch (err) {
      Log.warn('SessionDetail', '解析通知失败: $err');
      return;
    }
    if (ev.sessionId != widget.sessionId) return;
    final node = ev.node;

    if (node.type == 'user/message') {
      _dropLocalEcho();
    }

    if (!_historyReady && node.type != 'assistant/chunk') {
      _pendingNodes.add(node);
      return;
    }

    final changed = _reducer.apply(_items, node);
    if (changed) {
      setState(() {});
      _scrollToBottom();
    }
    if (node.type == 'assistant/message' || node.type == 'turn/end') {
      _runningSessionId = '';
      if (_running) setState(() => _running = false);
    }
  }

  void _dropLocalEcho() {
    for (var index = _items.length - 1; index >= 0; index--) {
      if (_items[index].key.startsWith('local-')) {
        setState(() => _items.removeAt(index));
        return;
      }
    }
  }

  Future<void> _loadHistory() async {
    final sessionId = widget.sessionId;
    try {
      final result = await SessionService.history(connectionService, sessionId, limit: 50);
      if (sessionId != widget.sessionId) return;
      final fresh = <ChatItem>[];
      _reducer.reset();
      for (final node in result.events) {
        _reducer.apply(fresh, node);
      }
      _reducer.finishAll(fresh);
      setState(() {
        _hasMore = result.hasMore;
        if (result.events.isNotEmpty) _firstSeq = result.events[0].seq;
        _historyReady = true;
        for (final node in _pendingNodes) {
          _reducer.apply(fresh, node);
        }
        _pendingNodes.clear();
        _items
          ..clear()
          ..addAll(fresh);
        _loading = false;
      });
      _scrollToBottom();
    } catch (err) {
      if (sessionId != widget.sessionId) return;
      setState(() {
        _loading = false;
        _historyReady = true;
      });
      _toastError(err);
      Log.warn('SessionDetail', '历史加载失败: $err');
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    final sessionId = widget.sessionId;
    setState(() => _loadingMore = true);
    try {
      final result = await SessionService.history(
        connectionService,
        sessionId,
        beforeSeq: _firstSeq,
        limit: 50,
      );
      if (sessionId != widget.sessionId) return;
      final older = <ChatItem>[];
      for (final node in result.events) {
        _reducer.apply(older, node);
      }
      _reducer.finishAll(older);
      setState(() {
        _hasMore = result.hasMore;
        if (result.events.isNotEmpty) _firstSeq = result.events[0].seq;
        _items
          ..clear()
          ..insertAll(0, older)
          ..addAll(_items);
      });
    } catch (err) {
      if (sessionId != widget.sessionId) return;
      _toastError(err);
    }
    if (mounted) setState(() => _loadingMore = false);
  }

  // ---------------------------------------------------------------------------
  // 滚动 & 辅助
  // ---------------------------------------------------------------------------

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 30), () {
      if (!mounted) return;
      if (!_scroller.hasClients) return;
      final max = _scroller.position.maxScrollExtent;
      _scroller.animateTo(
        max,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  void _dismissKeyboard() {
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    _keyboardUp = false;
  }

  // ---------------------------------------------------------------------------
  // 辅助方法
  // ---------------------------------------------------------------------------

  bool _canSend() {
    final hasContent = _draftController.text.trim().isNotEmpty || _attachments.isNotEmpty;
    return hasContent && !_sending && !_attachBusy && connectionService.isOnline();
  }

  double _chatFontSize() {
    return Tokens.fontSizeBody + 1;
  }

  String _welcomeSubtitle() {
    final appState = context.read<AppState>();
    final connState = appState.connState;
    if (connState == ConnStates.online) {
      return appState.currentPcName.isNotEmpty
          ? '已连接 ${appState.currentPcName}'
          : '已连接 PC 端 Harness';
    }
    if (connState == ConnStates.reconnecting) return '连接已断开，正在重连…';
    return '设备未连接';
  }

  String _sheetTitle() {
    if (_sheetKind == 'model') return '选择模型';
    if (_sheetKind == 'reasoning') return '推理等级';
    return '权限';
  }

  String _permissionName(String value, String fallback) {
    if (value == 'read-only') return '只读';
    if (value == 'workspace-write') return '工作区可写';
    if (value == 'danger-full-access') return '完全访问';
    return fallback;
  }

  ModelOptionInfo? _findModel(String provider, String modelId) {
    for (final model in _models) {
      if (model.provider == provider && model.modelId == modelId) return model;
    }
    return null;
  }

  void _applySelection(ModelSelectionInfo selection) {
    setState(() {
      _currentProvider = selection.provider;
      _currentModel = selection.model;
      _currentEffort = selection.reasoningEffort ?? '';
      final model = _findModel(selection.provider, selection.model);
      _reasoningOptions
        ..clear()
        ..addAll(model != null ? model.reasoningEfforts : const []);
      if (_reasoningOptions.isEmpty) {
        // 当前模型不支持推理等级，忽略服务端可能残留的旧值。
        _currentEffort = '';
      } else if (!_reasoningOptions.any((option) => option.id == _currentEffort)) {
        _currentEffort = model?.defaultEffort ?? '';
      }
      var label = model != null ? model.name : selection.model;
      if (_currentEffort.isNotEmpty) {
        var effortName = _currentEffort;
        for (final option in _reasoningOptions) {
          if (option.id == _currentEffort) effortName = option.name;
        }
        label = '$label · $effortName';
      }
      _modelLabel = label;
    });
  }

  Future<void> _loadModelState() async {
    if (!connectionService.isOnline()) return;
    try {
      final state = await SessionService.modelsState(
        connectionService,
        sessionId: widget.sessionId,
      );
      setState(() {
        _models
          ..clear()
          ..addAll(state.models);
        final current = state.selected ?? state.defaultInfo;
        if (current != null) {
          _applySelection(current);
        } else {
          _modelLabel = '未选择模型';
        }
      });
    } catch (err) {
      setState(() => _modelLabel = '模型不可用');
      Log.warn('SessionDetail', '模型目录加载失败: $err');
    }
  }

  Future<void> _loadPermissionState() async {
    if (!connectionService.isOnline()) return;
    try {
      final state = await SessionService.permissions(
        connectionService,
        sessionId: widget.sessionId,
      );
      setState(() {
        _permissionOptions
          ..clear()
          ..addAll(state.options);
        _currentPermission = state.current ??
            (_pendingPermission.isNotEmpty ? _pendingPermission : state.defaultPreset);
      });
    } catch (err) {
      Log.warn('SessionDetail', '权限目录加载失败: $err');
    }
  }

  // ---------------------------------------------------------------------------
  // Toast
  // ---------------------------------------------------------------------------

  void _toast(String message) {
    if (!mounted) return;
    _toastTimer?.cancel();
    _toastEntry?.remove();
    _toastEntry = null;
    _toastShowing = true;
    final overlay = Overlay.of(context, rootOverlay: true);
    final entry = OverlayEntry(
      builder: (ctx) => Positioned(
        top: MediaQuery.paddingOf(ctx).top + 64,
        left: 24,
        right: 24,
        child: IgnorePointer(
          child: AnimatedOpacity(
            opacity: _toastShowing ? 1 : 0,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            child: Material(
              color: Colors.transparent,
              child: Center(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, child) => Opacity(
                    opacity: value,
                    child: Transform.translate(
                      offset: Offset(0, -8 * (1 - value)),
                      child: child,
                    ),
                  ),
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 320),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Tokens.bgCard,
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.18),
                          blurRadius: 20,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Text(
                      message,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: Tokens.fontSizeBodyS,
                        color: Tokens.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    _toastEntry = entry;
    overlay.insert(entry);
    _toastTimer = Timer(const Duration(milliseconds: 1600), () {
      if (_toastEntry != entry) return;
      _toastShowing = false;
      entry.markNeedsBuild();
      _toastTimer = Timer(const Duration(milliseconds: 200), () {
        if (_toastEntry != entry) return;
        entry.remove();
        _toastEntry = null;
      });
    });
  }

  void _toastError(dynamic err) {
    String code = 'INTERNAL_ERROR';
    if (err is RpcError) {
      code = err.code;
    }
    _toast(errorText(code));
  }
}
