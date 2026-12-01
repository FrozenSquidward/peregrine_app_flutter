/**
 * 主页面骨架：左侧 Drawer（会话/工作区/设备）+ 右侧 EndDrawer（文件树）+ 中间 SessionChat。
 * 对应 HarmonyOS: pages/MainPage.ets
 */

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../common/log/logger.dart';
import '../common/theme/tokens.dart';
import '../model/device.dart';
import '../network/connection_service.dart';
import '../network/protocol_constants.dart';
import '../network/protocol_models.dart' hide ungroupedWorkspaceId;
import '../providers/app_state.dart';
import '../services/device_store.dart';
import '../services/session_service.dart';
import '../widgets/svg_icon.dart';
import '../main.dart' show connectionService, appState;
import 'approval_detail_page.dart';
import 'file_preview_page.dart';
import 'file_tree_panel.dart';
import 'session_chat.dart';

enum _SessionFilter { hideArchived, all, archivedOnly }

class MainPage extends StatefulWidget {
  const MainPage({super.key});

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  // 工作区 & 会话
  List<Workspace> _workspaces = [];
  String _workspaceId = '';
  String _workspaceName = '未分组';
  List<SessionMeta> _sessions = [];
  List<SessionMeta> _filteredSessions = [];
  _SessionFilter _sessionFilter = _SessionFilter.hideArchived;
  bool _loadingSessions = false;
  /// 搜索时使用的全量会话（跨工作区），避免搜索受当前工作区限制。
  List<SessionMeta> _allSessions = [];
  bool _loadingAllSessions = false;
  String _searchQuery = '';

  String _currentSessionId = '';
  String _currentSessionTitle = '';

  // 新建工作区
  bool _addingWorkspace = false;
  bool _creatingWorkspace = false;
  final TextEditingController _newWorkspaceNameCtrl = TextEditingController();
  final TextEditingController _searchCtrl = TextEditingController();
  String _newWorkspacePath = '';
  bool _dirPickerOpen = false;
  String _dirPickerCurrent = '';
  List<FileNode> _dirPickerDirs = [];
  bool _dirPickerLoading = false;

  String _lastConnState = '';
  /** 全屏左右滑动手势累计位移：右滑开左侧抽屉，左滑开文件树。 */
  double _gestureDx = 0;
  /** 本次手势是否已触发打开，避免重复调用。 */
  bool _gestureConsumed = false;

  @override
  void initState() {
    super.initState();
    _lastConnState = appState.connState;
    appState.addListener(_onAppStateChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _applySystemUiOverlay();
  }

  /// 底部系统导航栏跟随应用背景色，避免部分机型在页面底部留下白色条。
  void _applySystemUiOverlay() {
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness:
            Tokens.isLight ? Brightness.dark : Brightness.light,
        statusBarBrightness:
            Tokens.isLight ? Brightness.light : Brightness.dark,
        systemNavigationBarColor: Tokens.bgBase,
        systemNavigationBarDividerColor: Tokens.bgBase,
        systemNavigationBarIconBrightness:
            Tokens.isLight ? Brightness.dark : Brightness.light,
      ),
    );
  }

  @override
  void dispose() {
    appState.removeListener(_onAppStateChanged);
    _newWorkspaceNameCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onAppStateChanged() {
    final conn = appState.connState;
    if (conn == ConnStates.online && _lastConnState != ConnStates.online) {
      loadWorkspaces();
    }
    _lastConnState = conn;

    // 新审批到达：从任意页面弹出审批详情。
    final id = appState.approvalPromptId;
    if (id.isEmpty || appState.approvalOpen) return;
    appState.setApprovalPromptId('');
    _openApprovalPrompt(id);
  }

  void _openApprovalPrompt(String id) {
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ApprovalDetailPage(approvalId: id)),
    );
  }

  // ---------------- 启动初始化 ----------------

  Future<void> _bootstrap() async {
    try {
      // 设备状态刷新
      final devices = await DeviceStore.list();
      final currentId = await DeviceStore.loadCurrentId();
      DeviceRecord? target;
      for (final d in devices) {
        if (d.deviceId == currentId) {
          target = d;
          break;
        }
      }
      target ??= devices.isNotEmpty ? devices.first : null;
      if (target != null) {
        await connectionService.connect(target);
      }
    } catch (e) {
      Log.warn('MainPage', '启动初始化失败: $e');
    }

    // 延迟加载（等 hello 完成）
    Future.delayed(const Duration(seconds: 1), () {
      if (mounted && connectionService.isOnline()) {
        loadWorkspaces();
      }
    });
  }

  // ---------------- 数据加载 ----------------

  Future<void> loadWorkspaces() async {
    try {
      final raw = await connectionService.request(Methods.workspaceList, const EmptyParams());
      final result = WorkspaceListResult.fromJson(raw as Map<String, dynamic>);
      final workspaces = result.workspaces;

      // 回退到未分组
      bool stillValid = false;
      for (final w in workspaces) {
        if (w.workspaceId == _workspaceId) {
          stillValid = true;
          break;
        }
      }
      if (!stillValid && workspaces.isNotEmpty) {
        final fallback = workspaces.firstWhere(
          (w) => w.workspaceId == ungroupedWorkspaceId,
          orElse: () => workspaces.first,
        );
        _workspaceId = fallback.workspaceId;
        _workspaceName = fallback.name;
        _currentSessionId = '';
        _currentSessionTitle = '';
      }

      if (!mounted) return;
      setState(() {
        _workspaces = workspaces;
      });
      loadSessions();
    } catch (e) {
      Log.warn('MainPage', '工作区加载失败: $e');
      loadSessions();
    }
  }

  Future<void> loadSessions() async {
    setState(() => _loadingSessions = true);
    try {
      final params = SessionListParams()
        ..limit = 50
        ..workspaceId = _workspaceId.isEmpty ? null : _workspaceId;
      final raw = await connectionService.request(Methods.sessionList, params);
      final result = SessionListResult.fromJson(raw as Map<String, dynamic>);
      final all = result.sessions;

      // 同步当前会话标题
      for (final s in all) {
        if (s.sessionId == _currentSessionId && s.title.isNotEmpty) {
          _currentSessionTitle = s.title;
          break;
        }
      }

      if (!mounted) return;
      setState(() {
        _sessions = all;
        _applyFilter();
      });
    } catch (e) {
      Log.warn('MainPage', '会话加载失败: $e');
      if (!mounted) return;
      setState(() {
        _sessions = [];
        _applyFilter();
      });
    } finally {
      if (mounted) setState(() => _loadingSessions = false);
    }

    // 搜索态下同步刷新全量会话，避免搜索结果中的标题/归档状态过期。
    if (_searchQuery.isNotEmpty) _loadAllSessions();
  }

  /// 搜索词变化：首次输入时拉取全部会话，之后在本地按名称过滤。
  void _onSearchChanged(String value) {
    final query = value.trim().toLowerCase();
    final wasEmpty = _searchQuery.isEmpty;
    _searchQuery = query;
    if (query.isNotEmpty && wasEmpty) {
      _loadAllSessions();
    }
    setState(_applyFilter);
  }

  /// 分页拉取全部工作区的会话，供名称搜索使用（服务端无会话搜索接口）。
  Future<void> _loadAllSessions() async {
    if (_loadingAllSessions) return;
    _loadingAllSessions = true;
    if (mounted) setState(() => _loadingSessions = true);
    try {
      final all = <SessionMeta>[];
      String? cursor;
      for (var page = 0; page < 20; page++) {
        final params = SessionListParams()..limit = 100;
        if (cursor != null && cursor.isNotEmpty) params.cursor = cursor;
        final raw = await connectionService.request(Methods.sessionList, params);
        final result = SessionListResult.fromJson(raw as Map<String, dynamic>);
        all.addAll(result.sessions);
        cursor = result.nextCursor;
        if (cursor == null || cursor.isEmpty) break;
      }
      _allSessions = all;
    } catch (e) {
      Log.warn('MainPage', '全部会话加载失败: $e');
    } finally {
      _loadingAllSessions = false;
      if (mounted) {
        setState(() {
          _loadingSessions = false;
          _applyFilter();
        });
      }
    }
  }

  void _applyFilter() {
    final query = _searchQuery;
    // 有搜索词时检索全部工作区的会话，不受当前工作区限制。
    final source = query.isEmpty ? _sessions : _allSessions;
    Iterable<SessionMeta> base;
    switch (_sessionFilter) {
      case _SessionFilter.all:
        base = source;
        break;
      case _SessionFilter.archivedOnly:
        base = source.where((s) => s.archived);
        break;
      case _SessionFilter.hideArchived:
        base = source.where((s) => !s.archived);
        break;
    }
    _filteredSessions = query.isEmpty
        ? base.toList()
        : base.where((s) => s.title.toLowerCase().contains(query)).toList();
  }

  void selectWorkspace(Workspace item) {
    _searchCtrl.clear();
    _searchQuery = '';
    setState(() {
      _workspaceId = item.workspaceId;
      _workspaceName = item.name;
      _currentSessionId = '';
      _currentSessionTitle = '';
    });
    loadSessions();
  }

  void openSession(SessionMeta item) {
    // 全局搜索中打开的会话可能属于其它工作区，需同步切换，保证文件树与新建会话上下文一致。
    final switched =
        item.workspaceId.isNotEmpty && item.workspaceId != _workspaceId;
    setState(() {
      _currentSessionId = item.sessionId;
      _currentSessionTitle = item.title.isEmpty ? '会话' : item.title;
      if (switched) {
        _workspaceId = item.workspaceId;
        _workspaceName = _workspaceNameOf(item.workspaceId);
      }
    });
    _scaffoldKey.currentState?.closeDrawer();
    if (switched) loadSessions();
  }

  void createNewSession() {
    SystemChannels.textInput.invokeMethod('TextInput.hide');
    setState(() {
      _currentSessionId = '';
      _currentSessionTitle = '';
    });
    _scaffoldKey.currentState?.closeDrawer();
  }

  void newSessionInWorkspace(Workspace item) {
    selectWorkspace(item);
    _scaffoldKey.currentState?.closeDrawer();
  }

  Future<void> togglePin(SessionMeta item) async {
    try {
      await SessionService.setPinned(connectionService, item.sessionId, !item.pinned);
      loadSessions();
    } catch (e) {
      _toastError(e, '置顶失败');
    }
  }

  Future<void> fork(SessionMeta item) async {
    try {
      final result = await SessionService.fork(connectionService, item.sessionId);
      _scaffoldKey.currentState?.closeDrawer();
      setState(() {
        _currentSessionId = result.sessionId;
        _currentSessionTitle = '分叉会话';
      });
      loadSessions();
      _toast('已分叉新会话');
    } catch (e) {
      _toastError(e, '分叉失败');
    }
  }

  Future<void> archive(SessionMeta item) async {
    final next = !item.archived;
    try {
      await SessionService.setArchived(connectionService, item.sessionId, next);
      if (next && _currentSessionId == item.sessionId) {
        setState(() {
          _currentSessionId = '';
          _currentSessionTitle = '';
        });
      }
      loadSessions();
      _toast(next ? '已归档会话' : '已取消归档');
    } catch (e) {
      _toastError(e, next ? '归档失败' : '取消归档失败');
    }
  }

  Future<void> renameSession(SessionMeta item) async {
    // 简化：弹出 AlertDialog 让用户输入新名称
    final controller = TextEditingController(text: item.title);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('重命名会话'),
        content: TextField(controller: controller),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('确定')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final name = controller.text.trim();
    if (name.isEmpty) {
      _toast('名称不能为空');
      return;
    }
    try {
      await SessionService.rename(connectionService, item.sessionId, name);
      if (_currentSessionId == item.sessionId) {
        setState(() => _currentSessionTitle = name);
      }
      loadSessions();
    } catch (e) {
      _toastError(e, '重命名失败');
    }
  }

  void copySessionId(SessionMeta item) async {
    try {
      await Clipboard.setData(ClipboardData(text: item.sessionId));
      _toast('已复制 Session ID');
    } catch (_) {
      Log.warn('MainPage', '复制 Session ID 失败');
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  void _toastError(Object err, String fallback) {
    String code = 'INTERNAL_ERROR';
    if (err is RpcError) code = err.code;
    _toast('$fallback（${errorText(code)}）');
  }

  // ---------------- UI ----------------

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: Tokens.bgBase,
      drawerEnableOpenDragGesture: true,
      endDrawerEnableOpenDragGesture: true,
      onDrawerChanged: _handleDrawerChanged,
      onEndDrawerChanged: _handleDrawerChanged,
      drawer: _buildDrawer(state),
      endDrawer: _buildFileTreeDrawer(state),
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: (_) {
          _gestureDx = 0;
          _gestureConsumed = false;
        },
        onHorizontalDragUpdate: _onHorizontalDragUpdate,
        onHorizontalDragEnd: _onHorizontalDragEnd,
        child: SessionChat(
          sessionId: _currentSessionId,
          sessionTitle: _currentSessionTitle,
          workspaceName: _workspaceName,
          workspaceId: _workspaceId,
          workspaces: _workspaces,
          onOpenDrawer: () => _scaffoldKey.currentState?.openDrawer(),
          onNewSession: createNewSession,
          onSessionCreated: (id) {
            setState(() {
              _currentSessionId = id;
              _currentSessionTitle = '新会话';
            });
            loadSessions();
          },
          onAddDevice: () {
            _scaffoldKey.currentState?.closeDrawer();
            Navigator.pushNamed(context, '/add-device');
          },
          onSwitchWorkspace: selectWorkspace,
        ),
      ),
    );
  }

  /// 对应 HarmonyOS MainPage 的 PanGesture：右滑打开会话抽屉，左滑打开文件树。
  /// 越过阈值即刻打开，让抽屉跟手出现，而不是松手后才跳变。
  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    _gestureDx += details.delta.dx;
    if (_gestureConsumed) return;
    if (_gestureDx > 60) {
      _openSidePanel(toRight: true);
    } else if (_gestureDx < -60 && appState.currentDeviceName.isNotEmpty) {
      _openSidePanel(toRight: false);
    }
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    if (!_gestureConsumed) {
      final double velocity = details.primaryVelocity ?? 0;
      if (velocity > 300) {
        _openSidePanel(toRight: true);
      } else if (velocity < -300 && appState.currentDeviceName.isNotEmpty) {
        _openSidePanel(toRight: false);
      }
    }
    _gestureDx = 0;
    _gestureConsumed = false;
  }

  void _openSidePanel({required bool toRight}) {
    _gestureConsumed = true;
    _dismissKeyboard();
    if (toRight) {
      _scaffoldKey.currentState?.openDrawer();
    } else {
      _scaffoldKey.currentState?.openEndDrawer();
    }
  }

  /// 抽屉打开时统一收起软键盘，避免边缘滑动打开抽屉后键盘仍停留在屏幕上。
  void _handleDrawerChanged(bool opened) {
    if (!opened) return;
    _dismissKeyboard();
    // 抽屉打开时可能恢复内部输入框的焦点，下一帧再收起一次。
    WidgetsBinding.instance.addPostFrameCallback((_) => _dismissKeyboard());
  }

  void _dismissKeyboard() {
    FocusManager.instance.primaryFocus?.unfocus();
  }

  // ---------------- Drawer ----------------

  Widget _buildDrawer(AppState state) {
    // 对应 HarmonyOS：侧栏宽度 82%，最宽 360；屏幕再宽也不整屏铺满。
    final double drawerWidth =
        (MediaQuery.sizeOf(context).width * 0.82).clamp(240.0, 360.0);
    return Drawer(
      width: drawerWidth,
      child: Container(
        width: double.infinity,
        height: double.infinity,
        color: Tokens.bgElevated,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Tokens.pagePadding,
              vertical: 24,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 搜索框（占位）
                _drawerSearchBar(),
                const SizedBox(height: 16),

                // 工作区标题栏
                _drawerWorkspaceHeader(state),
                if (_addingWorkspace) _addWorkspaceForm(),
                const SizedBox(height: 8),

                // 工作区列表
                Expanded(
                  flex: 0,
                  child: SizedBox(
                    height: _workspaces.length > 5 ? 180 : null,
                    child: ListView.builder(
                      shrinkWrap: _workspaces.length <= 5,
                      itemCount: _workspaces.length,
                      itemBuilder: (_, i) => _workspaceTile(_workspaces[i]),
                    ),
                  ),
                ),

                const SizedBox(height: 4),
                Divider(height: 1, color: Tokens.lineDivider),
                const SizedBox(height: 8),
                Text('会话', style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 4),

                // 会话列表
                Expanded(
                  child: _loadingSessions
                      ? Center(
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Tokens.brandPrimary,
                            ),
                          ),
                        )
                      : _filteredSessions.isEmpty
                          ? Center(
                              child: Text(
                                _sessionEmptyText(state),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            )
                          : ListView.builder(
                              itemCount: _filteredSessions.length,
                              itemBuilder: (_, i) => _sessionTile(_filteredSessions[i]),
                            ),
                ),

                Divider(height: 1, color: Tokens.lineDivider),
                const SizedBox(height: 8),
                _deviceStatusBar(state),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _drawerSearchBar() {
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: Tokens.bgInput,
        borderRadius: BorderRadius.circular(Tokens.radiusButton),
      ),
      child: TextField(
        controller: _searchCtrl,
        textInputAction: TextInputAction.search,
        onChanged: _onSearchChanged,
        style: TextStyle(
          fontSize: Tokens.fontSizeBodyS,
          color: Tokens.textPrimary,
        ),
        decoration: InputDecoration(
          hintText: '搜索对话名称',
          hintStyle: TextStyle(color: Tokens.textTertiary),
          border: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
      ),
    );
  }

  Widget _drawerWorkspaceHeader(AppState state) {
    return Row(
      children: [
        Text('工作区', style: Theme.of(context).textTheme.bodySmall),
        const Spacer(),
        GestureDetector(
          onTap: () => _showFilterMenu(),
          child: SvgIcon(
            name: 'ic_filter.svg',
            size: 16,
            color: _sessionFilter == _SessionFilter.hideArchived
                ? Tokens.textSecondary
                : Tokens.brandPrimary,
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: () => setState(() => _addingWorkspace = !_addingWorkspace),
          child: Padding(
            padding: EdgeInsets.all(4),
            child: SvgIcon(name: 'ic_nav_add.svg', size: 18, color: Tokens.textSecondary),
          ),
        ),
      ],
    );
  }

  void _showFilterMenu() {
    final RenderBox? overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) return;
    showMenu<_SessionFilter>(
      context: context,
      position: RelativeRect.fromLTRB(100, 100, 100, 100),
      items: [
        PopupMenuItem(value: _SessionFilter.hideArchived, child: const Text('隐藏已归档')),
        PopupMenuItem(value: _SessionFilter.all, child: const Text('全部对话')),
        PopupMenuItem(value: _SessionFilter.archivedOnly, child: const Text('仅已归档')),
      ],
    ).then((v) {
      if (v != null) {
        setState(() {
          _sessionFilter = v;
          _applyFilter();
        });
      }
    });
  }

  Widget _workspaceTile(Workspace item) {
    final selected = item.workspaceId == _workspaceId;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2),
      decoration: BoxDecoration(
        color: selected ? Tokens.brandSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(Tokens.radiusTag),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(Tokens.radiusTag),
        onTap: () => selectWorkspace(item),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            children: [
              // 当前工作区左侧色条，明确标出当前选择。
              Container(
                width: 3,
                height: 18,
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  color: selected ? Tokens.brandPrimary : Colors.transparent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Expanded(
                child: Text(
                  item.name,
                  style: TextStyle(
                    fontSize: Tokens.fontSizeBody,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    color: selected ? Tokens.brandPrimary : Tokens.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                '${item.sessionCount}',
                style: TextStyle(fontSize: Tokens.fontSizeCaption, color: Tokens.textTertiary),
              ),
              const SizedBox(width: 4),
              GestureDetector(
                onTapDown: (detail) => _showWorkspaceMenu(item, detail),
                child: SvgIcon(name: 'ic_more.svg', size: 16, color: Tokens.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showWorkspaceMenu(Workspace item, TapDownDetails detail) {
    showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        detail.globalPosition.dx,
        detail.globalPosition.dy,
        detail.globalPosition.dx + 1,
        detail.globalPosition.dy + 1,
      ),
      items: [
        const PopupMenuItem(value: 'new', child: Text('新建会话')),
        if (item.workspaceId != ungroupedWorkspaceId) ...[
          const PopupMenuItem(value: 'rename', child: Text('重命名')),
          const PopupMenuItem(value: 'delete', child: Text('删除工作区')),
        ],
      ],
    ).then((v) {
      if (v == 'new') newSessionInWorkspace(item);
      if (v == 'rename') _renameWorkspace(item);
      if (v == 'delete') _deleteWorkspace(item);
    });
  }

  // ---------------- 工作区管理 ----------------

  Future<void> _renameWorkspace(Workspace item) async {
    final controller = TextEditingController(text: item.name);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Tokens.bgElevated,
        title: Text('重命名工作区', style: TextStyle(color: Tokens.textPrimary)),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: TextStyle(color: Tokens.textPrimary),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('确定')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final name = controller.text.trim();
    if (name.isEmpty) {
      _toast('名称不能为空');
      return;
    }
    try {
      final params = WorkspaceRenameParams()
        ..workspaceId = item.workspaceId
        ..name = name;
      await connectionService.request(Methods.workspaceRename, params);
      if (_workspaceId == item.workspaceId) {
        setState(() => _workspaceName = name);
      }
      loadWorkspaces();
    } catch (e) {
      _toastError(e, '重命名失败');
    }
  }

  Future<void> _deleteWorkspace(Workspace item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Tokens.bgElevated,
        title: Text('删除工作区', style: TextStyle(color: Tokens.textPrimary)),
        content: Text(
          '确定删除工作区「${item.name}」吗？仅解除注册，不会删除磁盘文件。',
          style: TextStyle(color: Tokens.textSecondary),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('取消')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text('删除', style: TextStyle(color: Tokens.stateDanger)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final params = WorkspaceDeleteParams()..workspaceId = item.workspaceId;
      await connectionService.request(Methods.workspaceDelete, params);
      if (_workspaceId == item.workspaceId) {
        setState(() {
          _workspaceId = '';
          _workspaceName = '未分组';
          _currentSessionId = '';
          _currentSessionTitle = '';
        });
      }
      loadWorkspaces();
    } catch (e) {
      _toastError(e, '删除失败');
    }
  }

  Widget _addWorkspaceForm() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Tokens.bgCard,
        borderRadius: BorderRadius.circular(Tokens.radiusCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _newWorkspaceNameCtrl,
            style: TextStyle(fontSize: Tokens.fontSizeBodyS, color: Tokens.textPrimary),
            decoration: InputDecoration(
              hintText: '文件夹名称',
              hintStyle: TextStyle(color: Tokens.textTertiary),
              isDense: true,
              filled: true,
              fillColor: Tokens.bgInput,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(Tokens.radiusTag),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  _newWorkspacePath.isNotEmpty ? _newWorkspacePath : '选择上级目录',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: Tokens.fontSizeBodyS,
                    color: _newWorkspacePath.isNotEmpty ? Tokens.textPrimary : Tokens.textTertiary,
                  ),
                ),
              ),
              TextButton(
                onPressed: _toggleDirPicker,
                child: const Text('浏览目录', style: TextStyle(fontSize: Tokens.fontSizeCaption)),
              ),
            ],
          ),
          if (_dirPickerOpen) _buildDirPicker(),
          Row(
            children: [
              TextButton(
                onPressed: () {
                  setState(() {
                    _addingWorkspace = false;
                    _newWorkspaceNameCtrl.clear();
                    _newWorkspacePath = '';
                    _dirPickerOpen = false;
                    _dirPickerCurrent = '';
                    _dirPickerDirs = [];
                  });
                },
                child: Text('取消', style: TextStyle(color: Tokens.textTertiary)),
              ),
              const Spacer(),
              TextButton(
                onPressed: _creatingWorkspace ? null : _addWorkspace,
                child: Text(_creatingWorkspace ? '创建中…' : '创建'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDirPicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                _dirPickerCurrent.isNotEmpty ? _dirPickerCurrent : '我的电脑',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: Tokens.fontSizeCaption, color: Tokens.textTertiary),
              ),
            ),
            if (_dirPickerCurrent.isNotEmpty)
              TextButton(
                onPressed: _goUpDir,
                child: const Text('↑ 上一级', style: TextStyle(fontSize: Tokens.fontSizeCaption)),
              ),
          ],
        ),
        if (_dirPickerLoading)
          SizedBox(
            height: 40,
            child: Center(
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: Tokens.brandPrimary),
              ),
            ),
          )
        else if (_dirPickerDirs.isEmpty)
          SizedBox(
            height: 40,
            child: Center(
              child: Text(
                '此目录下没有子目录',
                style: TextStyle(fontSize: Tokens.fontSizeCaption, color: Tokens.textTertiary),
              ),
            ),
          )
        else
          SizedBox(
            height: 160,
            child: ListView.builder(
              itemCount: _dirPickerDirs.length,
              itemBuilder: (_, i) {
                final node = _dirPickerDirs[i];
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    node.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: Tokens.fontSizeBodyS, color: Tokens.textPrimary),
                  ),
                  trailing: Icon(Icons.chevron_right, size: 16, color: Tokens.textTertiary),
                  onTap: () => _loadDirs(node.path),
                );
              },
            ),
          ),
        if (_dirPickerCurrent.isNotEmpty)
          TextButton(
            onPressed: () {
              setState(() {
                _newWorkspacePath = _dirPickerCurrent;
                _dirPickerOpen = false;
              });
            },
            child: const Text('选择此目录', style: TextStyle(fontSize: Tokens.fontSizeCaption)),
          ),
      ],
    );
  }

  Future<void> _toggleDirPicker() async {
    final open = !_dirPickerOpen;
    setState(() => _dirPickerOpen = open);
    if (open && _dirPickerDirs.isEmpty) {
      await _loadDirs(_dirPickerCurrent);
    }
  }

  Future<void> _loadDirs(String path) async {
    setState(() => _dirPickerLoading = true);
    try {
      final params = FsDirsParams()..path = path;
      final raw = await connectionService.request(Methods.fsDirs, params);
      final map = raw as Map<String, dynamic>;
      final current = map['current'] as String? ?? '';
      final dirs = (map['dirs'] as List<dynamic>?)
              ?.map((e) => FileNode.fromJson(e as Map<String, dynamic>))
              .toList() ??
          <FileNode>[];
      if (!mounted) return;
      setState(() {
        _dirPickerCurrent = current;
        _dirPickerDirs = dirs;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _dirPickerDirs = []);
      _toastError(e, '目录加载失败');
    } finally {
      if (mounted) setState(() => _dirPickerLoading = false);
    }
  }

  void _goUpDir() {
    if (_dirPickerCurrent.isEmpty) return;
    _loadDirs(_parentDirOf(_dirPickerCurrent));
  }

  String _parentDirOf(String value) {
    var p = value;
    while (p.length > 1 && (p.endsWith('\\') || p.endsWith('/'))) {
      p = p.substring(0, p.length - 1);
    }
    final backslash = p.lastIndexOf('\\');
    final slash = p.lastIndexOf('/');
    final idx = backslash > slash ? backslash : slash;
    if (idx <= 0) return '';
    final parent = p.substring(0, idx);
    if (parent.length == 2 && parent[1] == ':') return '$parent\\';
    return parent;
  }

  Future<void> _addWorkspace() async {
    final parent = _newWorkspacePath.trim();
    if (parent.isEmpty) {
      _toast('请选择上级目录');
      return;
    }
    final name = _newWorkspaceNameCtrl.text.trim();
    if (name.isEmpty) {
      _toast('请输入文件夹名称');
      return;
    }
    if (_creatingWorkspace) return;
    setState(() => _creatingWorkspace = true);
    try {
      final params = WorkspaceCreateParams()
        ..path = parent
        ..name = name;
      final raw = await connectionService.request(Methods.workspaceCreate, params);
      final result = WorkspaceCreateResult.fromJson(raw as Map<String, dynamic>);
      if (!mounted) return;
      setState(() {
        _addingWorkspace = false;
        _newWorkspaceNameCtrl.clear();
        _newWorkspacePath = '';
        _dirPickerOpen = false;
      });
      await loadWorkspaces();
      if (mounted) selectWorkspace(result.workspace);
    } catch (e) {
      _toastError(e, '新建工作区失败');
    } finally {
      if (mounted) setState(() => _creatingWorkspace = false);
    }
  }

  Widget _sessionTile(SessionMeta item) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: InkWell(
        onTap: () => openSession(item),
        borderRadius: BorderRadius.circular(Tokens.radiusTag),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (item.pinned)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                            margin: const EdgeInsets.only(right: 6),
                            decoration: BoxDecoration(
                              color: Tokens.brandSoft,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text('置顶',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: Tokens.brandPrimary,
                                )),
                          ),
                        if (item.archived)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                            margin: const EdgeInsets.only(right: 6),
                            decoration: BoxDecoration(
                              color: Tokens.bgInput,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text('归档',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: Tokens.textTertiary,
                                )),
                          ),
                        Expanded(
                          child: Text(
                            item.title.isEmpty ? '未命名会话' : item.title,
                            style: TextStyle(fontSize: Tokens.fontSizeBody, color: Tokens.textPrimary),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      // 全局搜索结果显示所属工作区，便于区分跨工作区的同名会话。
                      _searchQuery.isEmpty
                          ? _relativeTime(item.lastActivityAt)
                          : '${_workspaceNameOf(item.workspaceId)} · ${_relativeTime(item.lastActivityAt)}',
                      style: TextStyle(fontSize: Tokens.fontSizeCaption, color: Tokens.textTertiary),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTapDown: (detail) => _showSessionMenu(item, detail),
                child: Padding(
                  padding: EdgeInsets.all(6),
                  child: SvgIcon(name: 'ic_more.svg', size: 16, color: Tokens.textSecondary),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showSessionMenu(SessionMeta item, TapDownDetails detail) {
    showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        detail.globalPosition.dx,
        detail.globalPosition.dy,
        detail.globalPosition.dx + 1,
        detail.globalPosition.dy + 1,
      ),
      items: [
        PopupMenuItem(
          value: 'pin',
          child: Text(item.pinned ? '取消置顶' : '置顶会话'),
        ),
        const PopupMenuItem(value: 'rename', child: Text('重命名')),
        const PopupMenuItem(value: 'fork', child: Text('分叉会话')),
        const PopupMenuItem(value: 'copy', child: Text('复制 Session ID')),
        PopupMenuItem(
          value: 'archive',
          child: Text(item.archived ? '取消归档' : '归档会话'),
        ),
      ],
    ).then((v) {
      switch (v) {
        case 'pin':
          togglePin(item);
          break;
        case 'rename':
          renameSession(item);
          break;
        case 'fork':
          fork(item);
          break;
        case 'copy':
          copySessionId(item);
          break;
        case 'archive':
          archive(item);
          break;
      }
    });
  }

  Widget _deviceStatusBar(AppState state) {
    final dotColor = switch (state.connState) {
      ConnStates.online => Tokens.stateOnline,
      ConnStates.invalid => Tokens.stateInvalid,
      _ => Tokens.stateOffline,
    };
    final label = state.currentDeviceName.isEmpty ? '未选择设备' : state.currentDeviceName;
    final sub = state.currentPcName.isEmpty ? '点击管理设备' : state.currentPcName;

    return InkWell(
      onTap: () {
        _scaffoldKey.currentState?.closeDrawer();
        Navigator.pushNamed(context, '/devices');
      },
      borderRadius: BorderRadius.circular(Tokens.radiusTag),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(fontSize: Tokens.fontSizeBodyS, color: Tokens.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    sub,
                    style: TextStyle(fontSize: Tokens.fontSizeCaption, color: Tokens.textTertiary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            SvgIcon(name: 'ic_nav_settings.svg', size: 16, color: Tokens.textSecondary),
          ],
        ),
      ),
    );
  }

  Widget _buildFileTreeDrawer(AppState state) {
    return Drawer(
      child: FileTreePanel(
        workspaceId: _workspaceId,
        workspaceName: _workspaceName,
        workspaces: _workspaces,
        onClose: () => _scaffoldKey.currentState?.closeEndDrawer(),
        onSwitchWorkspace: selectWorkspace,
        onPreview: (node, localPath) {
          _scaffoldKey.currentState?.closeEndDrawer();
          final param = FileOpenParam(
            workspaceId: _workspaceId,
            path: node.path,
            name: node.name,
            mimeType: node.mimeType,
            size: node.size ?? 0,
            mtime: node.mtime,
            fileId: node.fileId,
            localPath: localPath,
          );
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => FilePreviewPage(param: param)),
          );
        },
      ),
    );
  }

  // ---------------- helpers ----------------

  String _workspaceNameOf(String workspaceId) {
    for (final w in _workspaces) {
      if (w.workspaceId == workspaceId) return w.name;
    }
    return workspaceId == ungroupedWorkspaceId ? '未分组' : _workspaceName;
  }

  String _relativeTime(int ts) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final diff = now - ts;
    if (diff < 60000) return '刚刚';
    if (diff < 3600000) return '${diff ~/ 60000} 分钟前';
    if (diff < 86400000) return '${diff ~/ 3600000} 小时前';
    if (diff < 7 * 86400000) return '${diff ~/ 86400000} 天前';
    final dt = DateTime.fromMillisecondsSinceEpoch(ts);
    return '${dt.month}-${dt.day}';
  }

  String _sessionEmptyText(AppState state) {
    if (_searchQuery.isNotEmpty) {
      return '未找到相关会话';
    }
    if (_sessions.isNotEmpty) {
      return _sessionFilter == _SessionFilter.archivedOnly ? '暂无已归档会话' : '没有符合筛选的会话';
    }
    return state.connState == ConnStates.online ? '当前工作区暂无会话' : '设备离线，暂无法加载会话';
  }
}
