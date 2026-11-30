/**
 * 下载服务：分块落盘、断点续传、MD5 校验、保留远端 mtime、写下载索引。
 * 对应 HarmonyOS entry/src/main/ets/services/download-service.ets
 */

import 'dart:io';
import 'dart:math' as math;

import '../common/log/logger.dart';
import '../common/util/file_kit.dart';
import '../model/transfer.dart';
import '../network/connection_service.dart';
import '../network/protocol_constants.dart';
import '../network/protocol_models.dart';
import 'file_store.dart';

const int _chunkBytes = 512 * 1024;

class DownloadService {
  static late String filesDir;

  static String localPathFor(String workspaceId, String relPath) {
    final scope = workspaceId.isNotEmpty ? _safeSegment(workspaceId) : 'default';
    return '$filesDir/Download/dsh-mobile/$scope/${_safeRelPath(relPath)}';
  }

  static String _safeRelPath(String relPath) {
    var normalized = relPath.replaceAll('\\', '/');
    if (normalized.length >= 2 && normalized[1] == ':') {
      normalized = normalized.substring(2);
    }
    final kept = <String>[];
    for (final part in normalized.split('/')) {
      if (part.isEmpty || part == '.' || part == '..') continue;
      kept.add(part);
    }
    return kept.isNotEmpty ? kept.join('/') : 'download.bin';
  }

  static String _safeSegment(String value) {
    const allowed = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.';
    var out = '';
    for (var i = 0; i < value.length; i++) {
      final ch = value[i];
      out += allowed.contains(ch) ? ch : '_';
    }
    if (out.isEmpty) return 'default';
    if (out.replaceAll('.', '').isEmpty) return 'default';
    return out;
  }

  static Future<String> download(
    ConnectionService conn, {
    required String workspaceId,
    required FileNode node,
    required String deviceId,
    void Function(TransferProgress)? onProgress,
    TransferSignal? signal,
  }) async {
    final localPath = localPathFor(workspaceId, node.path);
    final tempPath = '$localPath.part';

    // 1. 检查续传
    var startChunk = 0;
    final previous = await FileStore.getProgress(deviceId, workspaceId, node.path);
    if (previous != null &&
        previous.remoteFileId == node.fileId &&
        previous.tempPath == tempPath) {
      final tempFile = File(tempPath);
      if (await tempFile.exists() &&
          previous.doneChunks > 0 &&
          await tempFile.length() >= previous.doneChunks * _chunkBytes) {
        startChunk = previous.doneChunks;
        Log.info('Download', '续传 ${node.path} 从块 $startChunk');
      }
    }

    final parent = tempPath.substring(0, tempPath.lastIndexOf('/'));
    await FileKit.ensureDir(parent);
    if (startChunk == 0) {
      await FileKit.deleteIfExists(tempPath);
    }

    // 2. 用 RandomAccessFile 从 offset 追加写入
    final raf = await File(tempPath).open(mode: FileMode.append);

    String checksum = '';
    int totalSize = node.size ?? 0;

    try {
      final params = FsDownloadParams()
        ..path = node.path
        ..startChunk = startChunk
        ..fileId = node.fileId
        ..workspaceId = workspaceId.isEmpty ? null : workspaceId;

      final handle = conn.requestStream(
        Methods.fsDownload,
        params,
        (raw) {
          if (signal?.canceled == true) return;
          final chunk = FsChunk.fromJson(raw as Map<String, dynamic>);

          final bytes = FileKit.decodeBase64(chunk.data);
          // 同步写入保证分块按序落盘，避免 async 回调交错导致数据错位。
          raf.writeFromSync(bytes);

          totalSize = chunk.size;
          if (chunk.checksum != null && chunk.checksum!.isNotEmpty) {
            checksum = chunk.checksum!;
          }

          final progress = TransferProgress()
            ..totalBytes = chunk.size
            ..totalChunks = chunk.totalChunks
            ..receivedChunks = chunk.chunkIndex + 1
            ..receivedBytes = math.min(chunk.size, (chunk.chunkIndex + 1) * _chunkBytes);
          onProgress?.call(progress);

          // 非最后一块保存续传进度
          if (chunk.chunkIndex + 1 < chunk.totalChunks) {
            final record = DownloadProgressEntry()
              ..deviceId = deviceId
              ..workspaceId = workspaceId
              ..remotePath = node.path
              ..remoteFileId = chunk.fileId
              ..totalChunks = chunk.totalChunks
              ..doneChunks = chunk.chunkIndex + 1
              ..tempPath = tempPath
              ..updatedAt = DateTime.now().millisecondsSinceEpoch;
            FileStore.saveProgress(record).catchError((_) {});
          }
        },
        60000,
      );

      await handle.done;
      await raf.flush();
      await raf.close();
    } catch (e) {
      try { await raf.close(); } catch (_) {}
      final code = e is RpcError ? e.code : 'INTERNAL_ERROR';
      if (code == 'CANCELED' || signal?.canceled == true) {
        await FileKit.deleteIfExists(tempPath);
        await FileStore.clearProgress(deviceId, workspaceId, node.path);
        throw RpcError('CANCELED', '已取消下载');
      }
      await FileKit.deleteIfExists(tempPath);
      await FileStore.clearProgress(deviceId, workspaceId, node.path);
      rethrow;
    }

    // 3. 完整性校验
    final tempFile = File(tempPath);
    final written = await tempFile.length();
    if (totalSize <= 0 || written != totalSize) {
      await FileKit.deleteIfExists(tempPath);
      await FileStore.clearProgress(deviceId, workspaceId, node.path);
      throw RpcError('INTERNAL_ERROR', '下载不完整');
    }
    if (checksum.isNotEmpty) {
      final md5Hex = await FileKit.md5OfFile(tempPath);
      if (md5Hex.toLowerCase() != checksum.toLowerCase()) {
        await FileKit.deleteIfExists(tempPath);
        await FileStore.clearProgress(deviceId, workspaceId, node.path);
        throw RpcError('CHECKSUM', '文件校验失败');
      }
    }

    // 4. 保留 mtime → 原子替换
    try {
      final modified = DateTime.fromMillisecondsSinceEpoch(node.mtime);
      await tempFile.setLastModified(modified);
    } catch (_) {
      Log.warn('Download', '设置文件 mtime 失败');
    }

    final finalFile = File(localPath);
    if (await finalFile.exists()) {
      await finalFile.delete();
    }
    await tempFile.rename(localPath);

    final index = DownloadIndexEntry()
      ..deviceId = deviceId
      ..workspaceId = workspaceId
      ..relPath = node.path
      ..remotePath = node.path
      ..remoteFileId = node.fileId
      ..remoteMtime = node.mtime
      ..remoteSize = totalSize
      ..downloadedAt = DateTime.now().millisecondsSinceEpoch
      ..checksum = checksum
      ..size = written;
    await FileStore.saveIndex(index);
    await FileStore.clearProgress(deviceId, workspaceId, node.path);
    return localPath;
  }
}
