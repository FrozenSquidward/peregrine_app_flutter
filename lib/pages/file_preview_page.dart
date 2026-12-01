/**
 * 文件预览/下载确认页。
 * 对应 HarmonyOS: entry/src/main/ets/pages/FilePreviewPage.ets
 */

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:provider/provider.dart';

import 'package:peregrine_app_flutter/common/theme/tokens.dart';
import 'package:peregrine_app_flutter/common/util/file_kit.dart';
import 'package:peregrine_app_flutter/common/util/format.dart';
import 'package:peregrine_app_flutter/model/transfer.dart';
import 'package:peregrine_app_flutter/network/protocol_models.dart';
import 'package:peregrine_app_flutter/providers/app_state.dart';
import 'package:peregrine_app_flutter/services/download_service.dart';
import 'package:peregrine_app_flutter/services/file_service.dart';

import '../main.dart' show connectionService;

const int _textLimit = 1024 * 1024;
const int _imageLimit = 5 * 1024 * 1024;

class FilePreviewPage extends StatefulWidget {
  final FileOpenParam param;

  const FilePreviewPage({super.key, required this.param});

  @override
  State<FilePreviewPage> createState() => _FilePreviewPageState();
}

class _FilePreviewPageState extends State<FilePreviewPage> {
  String _mode = 'loading'; // loading | text | image | info
  String _numbered = '';
  String _rawText = '';
  Uint8List? _imageBytes;
  String _message = '';
  bool _downloading = false;
  int _downloadPercent = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  bool get _isImage =>
      FileKit.isImageName(widget.param.name, widget.param.mimeType);
  bool get _isText =>
      FileKit.isTextName(widget.param.name, widget.param.mimeType);
  bool get _hasLocal => widget.param.localPath.isNotEmpty;

  int _effectiveSize() {
    if (_hasLocal) return FileKit.sizeOf(widget.param.localPath);
    return widget.param.size;
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _mode = 'loading';
      _message = '';
    });

    final size = _effectiveSize();

    try {
      if (_isImage) {
        await _loadImage(size);
      } else if (_isText) {
        await _loadText(size);
      } else {
        if (!mounted) return;
        setState(() {
          _mode = 'info';
        });
      }
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _mode = 'info';
        _message = err is RpcError ? err.message : '加载失败';
      });
    }
  }

  Future<void> _loadImage(int size) async {
    if (size > _imageLimit) {
      setState(() {
        _mode = 'info';
        _message = '图片超过 5MB，请下载后查看';
      });
      return;
    }
    if (_hasLocal) {
      final file = File(widget.param.localPath);
      if (await file.exists()) {
        final bytes = await file.readAsBytes();
        if (!mounted) return;
        setState(() {
          _imageBytes = bytes;
          _mode = 'image';
        });
        return;
      }
    }
    final result = await FileService.readBase64(
      connectionService,
      path: widget.param.path,
      workspaceId: widget.param.workspaceId,
    );
    final bytes = FileKit.decodeBase64(result.content);
    if (!mounted) return;
    setState(() {
      _imageBytes = bytes;
      _mode = 'image';
    });
  }

  Future<void> _loadText(int size) async {
    if (size > _textLimit) {
      setState(() {
        _mode = 'info';
        _message = '文件超过 1MB，建议下载后查看';
      });
      return;
    }
    String content = '';
    if (_hasLocal) {
      final text = await FileKit.readText(widget.param.localPath, _textLimit);
      content = text ?? '';
    } else {
      final result = await FileService.readText(
        connectionService,
        path: widget.param.path,
        workspaceId: widget.param.workspaceId,
      );
      content = result.content;
    }
    if (!mounted) return;
    setState(() {
      _rawText = content;
      _numbered = _withLineNumbers(content);
      _mode = 'text';
    });
  }

  String _withLineNumbers(String content) {
    final lines = content.split('\n');
    final width = '${lines.length}'.length;
    final buffer = StringBuffer();
    for (var i = 0; i < lines.length; i++) {
      var number = '${i + 1}';
      while (number.length < width) {
        number = ' $number';
      }
      buffer.writeln('$number  ${lines[i]}');
    }
    return buffer.toString();
  }

  Future<void> _download() async {
    if (_downloading) return;
    if (_hasLocal) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已在本机')),
      );
      return;
    }

    // FileNode 所有字段都是 final，必须用构造函数
    final node = FileNode(
      path: widget.param.path,
      name: widget.param.name,
      type: _guessType(widget.param.name, widget.param.mimeType),
      size: widget.param.size,
      mtime: widget.param.mtime,
      mimeType: widget.param.mimeType,
      fileId: widget.param.fileId,
      workspaceId: widget.param.workspaceId,
    );

    setState(() {
      _downloading = true;
      _downloadPercent = 0;
    });

    try {
      final deviceId = Provider.of<AppState>(context, listen: false).currentDeviceId;
      final localPath = await DownloadService.download(
        connectionService,
        workspaceId: widget.param.workspaceId,
        node: node,
        deviceId: deviceId,
        onProgress: (TransferProgress p) {
          if (!mounted) return;
          setState(() {
            _downloadPercent = p.percent();
          });
        },
        signal: TransferSignal(),
      );
      // FileOpenParam 字段非 final，可以赋值
      widget.param.localPath = localPath;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已下载到本机')),
      );
      await _load();
    } catch (err) {
      if (!mounted) return;
      final code = err is RpcError ? err.code : 'INTERNAL_ERROR';
      if (code != 'CANCELED') {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err is RpcError ? err.message : '下载失败')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _downloading = false;
        });
      }
    }
  }

  String _guessType(String name, String mimeType) {
    if (mimeType.isNotEmpty) return mimeType;
    final dot = name.lastIndexOf('.');
    if (dot > 0 && dot < name.length - 1) {
      return name.substring(dot + 1).toLowerCase();
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Tokens.bgBase,
      body: Column(
        children: [
          _buildHeader(),
          Expanded(child: _buildBody()),
          if (_downloading) _buildDownloadProgress(),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: EdgeInsets.only(
        top: MediaQuery.paddingOf(context).top + 4,
        left: 8,
        right: 16,
      ),
      child: SizedBox(
        height: 56,
        child: Row(
          children: [
            SizedBox(
              width: 44,
              height: 44,
              child: IconButton(
                icon: Icon(Icons.arrow_back, color: Tokens.textPrimary),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            Expanded(
              child: Text(
                widget.param.name,
                style: TextStyle(
                  fontSize: Tokens.fontSizeH2,
                  fontWeight: FontWeight.w500,
                  color: Tokens.textPrimary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ),
            if (_mode == 'text')
              SizedBox(
                width: 52,
                height: 44,
                child: GestureDetector(
                  onTap: _copyText,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      '复制',
                      style: TextStyle(
                        fontSize: Tokens.fontSizeBodyS,
                        color: Tokens.brandPrimary,
                      ),
                    ),
                  ),
                ),
              )
            else
              SizedBox(
                width: 52,
                height: 44,
                child: GestureDetector(
                  onTap: _download,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      '下载',
                      style: TextStyle(
                        fontSize: Tokens.fontSizeBodyS,
                        color: _hasLocal
                            ? Tokens.textTertiary
                            : Tokens.brandPrimary,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_mode == 'loading') {
      return Center(
        child: SizedBox(
          width: 32,
          height: 32,
          child: CircularProgressIndicator(
            strokeWidth: 3,
            valueColor: AlwaysStoppedAnimation<Color>(Tokens.brandPrimary),
          ),
        ),
      );
    }
    if (_mode == 'text') return _textView();
    if (_mode == 'image') return _imageView();
    return _infoView();
  }

  Widget _textView() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(
        horizontal: Tokens.pagePadding,
        vertical: 8,
      ),
      child: SelectableText(
        _numbered,
        style: TextStyle(
          fontSize: Tokens.fontSizeMono,
          color: Tokens.textSecondary,
        ),
      ),
    );
  }

  Widget _imageView() {
    if (_imageBytes == null) {
      return _infoView();
    }
    return Column(
      children: [
        Expanded(
          child: InteractiveViewer(
            minScale: 1,
            maxScale: 4,
            child: Center(
              child: Image.memory(
                _imageBytes!,
                fit: BoxFit.contain,
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(bottom: 16),
          child: Text(
            '双指缩放查看',
            style: TextStyle(
              fontSize: Tokens.fontSizeCaption,
              color: Tokens.textTertiary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _infoView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Tokens.pagePadding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.description, size: 64, color: Tokens.textTertiary),
            const SizedBox(height: 12),
            Text(
              widget.param.name,
              style: TextStyle(
                fontSize: Tokens.fontSizeBody,
                color: Tokens.textPrimary,
              ),
              maxLines: 2,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              _message.isNotEmpty ? _message : '该类型暂不支持内联预览',
              style: TextStyle(
                fontSize: Tokens.fontSizeBodyS,
                color: Tokens.textTertiary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              formatBytes(widget.param.size),
              style: TextStyle(
                fontSize: Tokens.fontSizeCaption,
                color: Tokens.textTertiary,
              ),
            ),
            const SizedBox(height: 24),
            if (!_hasLocal)
              SizedBox(
                width: 200,
                height: 44,
                child: ElevatedButton(
                  onPressed: _downloading ? null : _download,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Tokens.brandPrimary,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(Tokens.radiusButton),
                    ),
                  ),
                  child: const Text(
                    '下载到本机',
                    style: TextStyle(
                      fontSize: Tokens.fontSizeBodyS,
                      color: Colors.white,
                    ),
                  ),
                ),
              )
            else
              Column(
                children: [
                  Text(
                    '已下载到本机',
                    style: TextStyle(
                      fontSize: Tokens.fontSizeCaption,
                      color: Tokens.stateOnline,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: 200,
                    height: 44,
                    child: OutlinedButton(
                      onPressed: _openExternal,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Tokens.brandPrimary,
                        side: BorderSide(color: Tokens.brandPrimary),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(Tokens.radiusButton),
                        ),
                      ),
                      child: const Text(
                        '用其他应用打开',
                        style: TextStyle(fontSize: Tokens.fontSizeBodyS),
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDownloadProgress() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(
        left: Tokens.pagePadding,
        right: Tokens.pagePadding,
        top: 8,
        bottom: 12,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '下载中 $_downloadPercent%',
            style: TextStyle(
              fontSize: Tokens.fontSizeCaption,
              color: Tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: _downloadPercent / 100.0,
            backgroundColor: Tokens.bgInput,
            valueColor: AlwaysStoppedAnimation<Color>(Tokens.brandPrimary),
          ),
        ],
      ),
    );
  }

  Future<void> _copyText() async {
    await Clipboard.setData(ClipboardData(text: _rawText));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已复制到剪贴板')),
    );
  }

  /// 用手机上的其他应用打开本地文件（docx/xlsx/pdf 等）。
  Future<void> _openExternal() async {
    if (!_hasLocal) {
      _snack('请先下载到本机');
      return;
    }
    final file = File(widget.param.localPath);
    if (!await file.exists()) {
      _snack('本地文件不存在，请重新下载');
      return;
    }
    try {
      final result = await OpenFilex.open(
        widget.param.localPath,
        type: widget.param.mimeType,
      );
      if (result.type != ResultType.done) {
        _snack('未找到可打开该文件的应用');
      }
    } catch (_) {
      _snack('未找到可打开该文件的应用');
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }
}
