/**
 * 右侧文件树抽屉：浏览当前工作区目录、下载/续传、上传、预览入口。
 * 离线时只读展示上次缓存的目录结构，已下载文件仍可打开。
 *
 * 对应 HarmonyOS: entry/src/main/ets/components/FileTreePanel.ets
 */

import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../common/log/logger.dart';
import '../common/theme/tokens.dart';
import '../common/util/file_kit.dart';
import '../common/util/format.dart';
import '../main.dart' show connectionService;
import '../model/transfer.dart';
import '../network/connection_service.dart';
import '../network/protocol_models.dart';
import '../providers/app_state.dart';
import '../services/download_service.dart';
import '../services/file_service.dart';
import '../services/file_store.dart';

/// 目录行：节点 + 下载角标 + 展示用大小文本。
class _FileRow {
  final FileNode node;
  String badge = '';
  String sizeText = '';

  _FileRow(this.node);
}

class FileTreePanel extends StatefulWidget {
  final String workspaceId;
  final String workspaceName;
  final List<Workspace> workspaces;
  final VoidCallback onClose;
  final void Function(Workspace item) onSwitchWorkspace;
  final void Function(FileNode node, String localPath) onPreview;

  const FileTreePanel({
    super.key,
    required this.workspaceId,
    required this.workspaceName,
    required this.workspaces,
    required this.onClose,
    required this.onSwitchWorkspace,
    required this.onPreview,
  });

  @override
  State<FileTreePanel> createState() => _FileTreePanelState();
}

class _FileTreePanelState extends State<FileTreePanel> {
  String _dir = '';
  List<_FileRow> _rows = [];
  bool _loading = false;
  bool _loadingMore = false;
  String _cursor = '';
  bool _hasMore = false;
  String _error = '';
  bool _fromCache = false;
  int _downloaded = 0;

  bool _transferActive = false;
  String _transferLabel = '';
  int _transferPercent = 0;
  String _transferError = '';
  TransferSignal? _signal;

  String _deviceId = '';
  String _observedConn = '';

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    _deviceId = state.currentDeviceId;
    _observedConn = state.connState;
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadDir('', false));
  }

  @override
  void didUpdateWidget(covariant FileTreePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.workspaceId != widget.workspaceId) {
      _dir = '';
      _rows = [];
      _cursor = '';
      _hasMore = false;
      _error = '';
      _loadDir('', false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    _deviceId = state.currentDeviceId;
    if (state.connState != _observedConn) {
      final becameOnline = state.connState == ConnStates.online;
      _observedConn = state.connState;
      if (becameOnline && _fromCache && !_loading) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _loadDir(_dir, false);
        });
      }
    }

    final online = state.connState == ConnStates.online;

    return Container(
      width: double.infinity,
      height: double.infinity,
      color: Tokens.bgElevated,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            children: [
              _header(online),
              _breadcrumb(),
              if (!online) _offlineBanner(),
              Expanded(child: _body(online)),
              if (_transferActive || _transferError.isNotEmpty) _transferBar(),
              _footer(),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------- 顶部 ----------------

  Widget _header(bool online) {
    return SizedBox(
      height: 48,
      child: Padding(
        padding: const EdgeInsets.only(left: 16, right: 8),
        child: Row(
          children: [
            Flexible(
              child: PopupMenuButton<Workspace>(
                tooltip: '切换工作区',
                position: PopupMenuPosition.under,
                onSelected: widget.onSwitchWorkspace,
                itemBuilder: (_) => widget.workspaces
                    .map((w) => PopupMenuItem<Workspace>(
                          value: w,
                          child: Text(
                            w.name,
                            style: TextStyle(color: Tokens.textPrimary),
                          ),
                        ))
                    .toList(),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        widget.workspaceName.isEmpty ? '工作区' : widget.workspaceName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: Tokens.fontSizeBody,
                          color: Tokens.textPrimary,
                        ),
                      ),
                    ),
                    Text(
                      ' ▾',
                      style: TextStyle(
                        fontSize: Tokens.fontSizeBodyS,
                        color: Tokens.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Spacer(),
            _iconButton(
              Icons.upload_outlined,
              online ? Tokens.textPrimary : Tokens.textTertiary,
              _pickAndUpload,
            ),
            _iconButton(
              Icons.refresh,
              online ? Tokens.textPrimary : Tokens.textTertiary,
              () => _loadDir(_dir, false),
            ),
            _iconButton(
              _dir.isEmpty ? Icons.close : Icons.chevron_left,
              _dir.isEmpty ? Tokens.textTertiary : Tokens.textPrimary,
              () {
                if (_dir.isEmpty) {
                  widget.onClose();
                  return;
                }
                final parts = _dir.split('/');
                final parent =
                    parts.length <= 1 ? '' : parts.sublist(0, parts.length - 1).join('/');
                _loadDir(parent, false);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _iconButton(IconData icon, Color color, VoidCallback onTap) {
    return InkResponse(
      onTap: onTap,
      radius: 22,
      child: SizedBox(
        width: 40,
        height: 40,
        child: Icon(icon, size: 20, color: color),
      ),
    );
  }

  Widget _offlineBanner() {
    return InkWell(
      onTap: () => _loadDir(_dir, false),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        color: Tokens.warnSoft,
        child: Row(
          children: [
            Expanded(
              child: Text(
                _fromCache ? '当前离线，显示上次缓存' : '设备未连接',
                style: TextStyle(
                  fontSize: Tokens.fontSizeCaption,
                  color: Tokens.textPrimary,
                ),
              ),
            ),
            Text(
              '重连',
              style: TextStyle(
                fontSize: Tokens.fontSizeCaption,
                color: Tokens.brandPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------- 面包屑 ----------------

  Widget _breadcrumb() {
    final parts = _crumbParts();
    return SizedBox(
      height: 32,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            _crumb(
              widget.workspaceName.isEmpty ? '根目录' : widget.workspaceName,
              '',
            ),
            for (var i = 0; i < parts.length; i++) ...[
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  '/',
                  style: TextStyle(
                    fontSize: Tokens.fontSizeCaption,
                    color: Tokens.textTertiary,
                  ),
                ),
              ),
              _crumb(parts[i], _crumbPath(i)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _crumb(String label, String path) {
    return GestureDetector(
      onTap: () {
        if (path != _dir) _loadDir(path, false);
      },
      child: Text(
        label,
        maxLines: 1,
        style: TextStyle(
          fontSize: Tokens.fontSizeCaption,
          color: path == _dir ? Tokens.textPrimary : Tokens.textSecondary,
        ),
      ),
    );
  }

  List<String> _crumbParts() {
    if (_dir.isEmpty) return const [];
    return _dir.split('/');
  }

  String _crumbPath(int index) {
    final parts = _crumbParts();
    return parts.sublist(0, index + 1).join('/');
  }

  // ---------------- 主体 ----------------

  Widget _body(bool online) {
    if (_loading && _rows.isEmpty) {
      return Center(
        child: SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: Tokens.brandPrimary,
          ),
        ),
      );
    }
    if (_error.isNotEmpty && _rows.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _error,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: Tokens.fontSizeBodyS,
                color: Tokens.textTertiary,
              ),
            ),
            if (online)
              TextButton(
                onPressed: () => _loadDir(_dir, false),
                child: Text(
                  '重试',
                  style: TextStyle(color: Tokens.brandPrimary),
                ),
              ),
          ],
        ),
      );
    }
    if (_rows.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '该目录为空',
              style: TextStyle(fontSize: Tokens.fontSizeBodyS, color: Tokens.textTertiary),
            ),
            TextButton(
              onPressed: _pickAndUpload,
              child: Text(
                '上传文件',
                style: TextStyle(fontSize: Tokens.fontSizeBodyS, color: Tokens.brandPrimary),
              ),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      itemCount: _rows.length + (_hasMore ? 1 : 0),
      itemBuilder: (_, index) {
        if (index >= _rows.length) {
          return InkWell(
            onTap: _loadMore,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: Text(
                  _loadingMore ? '加载中…' : '加载更多',
                  style: TextStyle(
                    fontSize: Tokens.fontSizeCaption,
                    color: Tokens.brandPrimary,
                  ),
                ),
              ),
            ),
          );
        }
        return _rowItem(_rows[index], online);
      },
    );
  }

  Widget _rowItem(_FileRow row, bool online) {
    return InkWell(
      onTap: () => _openRow(row),
      child: SizedBox(
        height: 48,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              SizedBox(
                width: 28,
                child: Text(
                  _rowIcon(row.node),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 18),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row.node.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: Tokens.fontSizeBodyS,
                          color: Tokens.textPrimary,
                        ),
                      ),
                      if (row.sizeText.isNotEmpty)
                        Text(
                          row.sizeText,
                          style: TextStyle(
                            fontSize: Tokens.fontSizeCaption,
                            color: Tokens.textTertiary,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (row.badge.isNotEmpty)
                Text(
                  row.badge,
                  style: TextStyle(
                    fontSize: Tokens.fontSizeCaption,
                    color: row.badge == '✓' ? Tokens.stateOnline : Tokens.stateInvalid,
                  ),
                ),
              if (row.node.type == 'dir')
                Padding(
                  padding: EdgeInsets.only(left: 8),
                  child: Text(
                    '›',
                    style: TextStyle(fontSize: 18, color: Tokens.textTertiary),
                  ),
                )
              else
                SizedBox(
                  width: 40,
                  height: 40,
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      Icons.download_outlined,
                      size: 20,
                      color: online ? Tokens.textSecondary : Tokens.textTertiary,
                    ),
                    onPressed: online ? () => _downloadNode(row.node) : null,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _transferBar() {
    return Container(
      width: double.infinity,
      color: Tokens.bgCard,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _transferError.isNotEmpty ? _transferError : _transferLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: Tokens.fontSizeCaption,
                    color: _transferError.isNotEmpty
                        ? Tokens.stateDanger
                        : Tokens.textSecondary,
                  ),
                ),
              ),
              if (_transferActive) ...[
                Text(
                  '$_transferPercent%',
                  style: TextStyle(
                    fontSize: Tokens.fontSizeCaption,
                    color: Tokens.textTertiary,
                  ),
                ),
                const SizedBox(width: 12),
                GestureDetector(
                  onTap: () => _signal?.cancel(),
                  child: Text(
                    '取消',
                    style: TextStyle(
                      fontSize: Tokens.fontSizeCaption,
                      color: Tokens.stateDanger,
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (_transferActive) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: _transferPercent / 100.0,
                minHeight: 4,
                backgroundColor: Tokens.bgCard,
                valueColor: AlwaysStoppedAnimation<Color>(Tokens.brandPrimary),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _footer() {
    return SizedBox(
      height: 28,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Text(
              '${_rows.length} 项',
              style: TextStyle(
                fontSize: Tokens.fontSizeCaption,
                color: Tokens.textTertiary,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '· 已下载 $_downloaded 项',
              style: TextStyle(
                fontSize: Tokens.fontSizeCaption,
                color: Tokens.textTertiary,
              ),
            ),
            const Spacer(),
            if (_loading)
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Tokens.textTertiary,
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ---------------- 行为 ----------------

  void _openRow(_FileRow row) {
    if (row.node.type == 'dir') {
      _loadDir(row.node.path, false);
      return;
    }
    final local = DownloadService.localPathFor(widget.workspaceId, row.node.path);
    if (row.badge == '✓' && FileKit.exists(local)) {
      widget.onPreview(row.node, local);
      return;
    }
    widget.onPreview(row.node, '');
  }

  Future<void> _loadDir(String dir, bool append) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = '';
      if (!append) {
        _dir = dir;
        _cursor = '';
        _hasMore = false;
      }
    });
    try {
      if (connectionService.getState() != ConnStates.online) {
        await _loadCached(dir);
        return;
      }
      final result = await FileService.list(
        connectionService,
        dir: dir,
        workspaceId: widget.workspaceId,
        cursor: append ? _cursor : '',
      );
      final indexList = await FileStore.listIndex(_deviceId, widget.workspaceId);
      final fresh = _buildRows(result.nodes, indexList);
      if (!mounted) return;
      setState(() {
        _rows = append ? [..._rows, ...fresh] : fresh;
        _cursor = result.nextCursor ?? '';
        _hasMore = result.nextCursor != null;
        _fromCache = false;
        _downloaded = _countDownloaded(_rows);
      });
      if (!append) {
        await FileStore.saveDir(
          _deviceId,
          widget.workspaceId,
          dir,
          jsonEncode(result.toJson()),
        );
      }
    } catch (err) {
      final code = err is RpcError ? err.code : 'INTERNAL_ERROR';
      Log.warn('FilePanel', '目录加载失败 code=$code');
      if (!mounted) return;
      setState(() => _error = errorText(code));
      if (!append) await _loadCached(dir);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || _cursor.isEmpty) return;
    setState(() => _loadingMore = true);
    await _loadDir(_dir, true);
    if (mounted) setState(() => _loadingMore = false);
  }

  Future<void> _loadCached(String dir) async {
    final payload = await FileStore.loadDir(_deviceId, widget.workspaceId, dir);
    if (payload == null) {
      if (_rows.isEmpty && mounted) {
        setState(() => _error = '目录未缓存，请联网后查看');
      }
      return;
    }
    try {
      final result = FsListResult.fromJson(
        jsonDecode(payload) as Map<String, dynamic>,
      );
      final indexList = await FileStore.listIndex(_deviceId, widget.workspaceId);
      if (!mounted) return;
      setState(() {
        _rows = _buildRows(result.nodes, indexList);
        _downloaded = _countDownloaded(_rows);
        _fromCache = true;
        _error = '';
      });
    } catch (e) {
      Log.warn('FilePanel', '目录缓存解析失败');
    }
  }

  List<_FileRow> _buildRows(List<FileNode> nodes, List<DownloadIndexEntry> indexList) {
    final rows = <_FileRow>[];
    for (final node in nodes) {
      final row = _FileRow(node);
      if (node.type != 'dir') {
        row.sizeText = node.size != null ? formatBytes(node.size!) : '';
        row.badge = _badgeFor(node, indexList);
      }
      rows.add(row);
    }
    return rows;
  }

  String _badgeFor(FileNode node, List<DownloadIndexEntry> indexList) {
    for (final entry in indexList) {
      if (entry.relPath != node.path) continue;
      final local = DownloadService.localPathFor(widget.workspaceId, node.path);
      if (entry.remoteFileId == node.fileId && FileKit.exists(local)) {
        return '✓';
      }
      return '↻';
    }
    return '';
  }

  int _countDownloaded(List<_FileRow> rows) {
    var count = 0;
    for (final row in rows) {
      if (row.badge == '✓') count++;
    }
    return count;
  }

  String _rowIcon(FileNode node) {
    if (node.type == 'dir') return '📁';
    if (node.type == 'symlink') return '🔗';
    return '📄';
  }

  Future<void> _downloadNode(FileNode node) async {
    if (connectionService.getState() != ConnStates.online || _transferActive) return;
    final local = DownloadService.localPathFor(widget.workspaceId, node.path);
    final index = await FileStore.getIndex(_deviceId, widget.workspaceId, node.path);
    if (!mounted) return;
    if (index != null && index.remoteFileId == node.fileId && FileKit.exists(local)) {
      _toast('已下载过，正在打开本地副本');
      widget.onPreview(node, local);
      return;
    }
    if (index != null && index.remoteFileId != node.fileId) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Tokens.bgElevated,
          title: Text('文件已更新', style: TextStyle(color: Tokens.textPrimary)),
          content: Text(
            '远端「${node.name}」已变化，是否重新下载并覆盖本地副本？',
            style: TextStyle(color: Tokens.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('取消', style: TextStyle(color: Tokens.textTertiary)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('重新下载', style: TextStyle(color: Tokens.brandPrimary)),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      await _runDownload(node);
      return;
    }
    await _runDownload(node);
  }

  Future<void> _runDownload(FileNode node) async {
    setState(() {
      _transferActive = true;
      _transferError = '';
      _transferLabel = '下载 ${node.name}';
      _transferPercent = 0;
    });
    final signal = TransferSignal();
    _signal = signal;
    try {
      await DownloadService.download(
        connectionService,
        workspaceId: widget.workspaceId,
        node: node,
        deviceId: _deviceId,
        onProgress: (p) {
          if (mounted) setState(() => _transferPercent = p.percent());
        },
        signal: signal,
      );
      _toast('已下载 ${node.name}');
      await _refreshRows();
    } catch (err) {
      final code = err is RpcError ? err.code : 'INTERNAL_ERROR';
      if (code != 'CANCELED' && mounted) {
        setState(() => _transferError = errorText(code));
        Log.warn('FilePanel', '下载失败 code=$code');
      }
    } finally {
      if (mounted) {
        setState(() {
          _transferActive = false;
          _transferLabel = '';
          _transferPercent = 0;
        });
      }
      _signal = null;
    }
  }

  Future<void> _refreshRows() async {
    final indexList = await FileStore.listIndex(_deviceId, widget.workspaceId);
    final nodes = _rows.map((r) => r.node).toList();
    if (!mounted) return;
    setState(() {
      _rows = _buildRows(nodes, indexList);
      _downloaded = _countDownloaded(_rows);
    });
  }

  Future<void> _pickAndUpload() async {
    if (connectionService.getState() != ConnStates.online || _transferActive) return;
    FilePickerResult? picked;
    try {
      picked = await FilePicker.platform.pickFiles(allowMultiple: true);
    } catch (e) {
      Log.warn('FilePanel', '选择文件失败: $e');
      return;
    }
    final paths = picked?.files
            .map((f) => f.path)
            .whereType<String>()
            .toList() ??
        const <String>[];
    if (paths.isEmpty) return;

    setState(() {
      _transferActive = true;
      _transferError = '';
      _transferPercent = 0;
    });
    final signal = TransferSignal();
    _signal = signal;
    try {
      for (var i = 0; i < paths.length; i++) {
        if (!mounted) break;
        setState(() {
          _transferLabel = '上传 ${i + 1}/${paths.length}：${FileKit.nameFromPath(paths[i])}';
          _transferPercent = 0;
        });
        await FileService.upload(
          connectionService,
          path: paths[i],
          dir: _dir,
          workspaceId: widget.workspaceId,
          onProgress: (p) {
            if (mounted) setState(() => _transferPercent = p.percent());
          },
          signal: signal,
        );
      }
      _toast('已上传到 ${_dir.isEmpty ? '工作区根目录' : _dir}');
      await _loadDir(_dir, false);
    } catch (err) {
      final code = err is RpcError ? err.code : 'INTERNAL_ERROR';
      if (code != 'CANCELED' && mounted) {
        setState(() => _transferError = errorText(code));
        Log.warn('FilePanel', '上传失败 code=$code');
      }
    } finally {
      if (mounted) {
        setState(() {
          _transferActive = false;
          _transferLabel = '';
          _transferPercent = 0;
        });
      }
      _signal = null;
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }
}
