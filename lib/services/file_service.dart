/**
 * 文件 RPC 封装：目录列表、文本/Base64 读取、文件名搜索、分块上传。
 * 对应 HarmonyOS entry/src/main/ets/services/file-service.ets
 */

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';

import '../common/util/file_kit.dart';
import '../model/transfer.dart';
import '../network/connection_service.dart';
import '../network/protocol_constants.dart';
import '../network/protocol_models.dart';

const int _maxUploadBytes = 20 * 1024 * 1024;

class FileService {
  static Future<FsListResult> list(
    ConnectionService conn, {
    String dir = '',
    String workspaceId = '',
    String cursor = '',
  }) async {
    final params = FsListParams()
      ..dir = dir
      ..cursor = cursor.isEmpty ? null : cursor
      ..workspaceId = workspaceId.isEmpty ? null : workspaceId;
    final raw = await conn.request(Methods.workspaceFiles, params);
    final map = raw as Map<String, dynamic>;
    if (map['nodes'] == null) {
      return FsListResult(nodes: const [], nextCursor: null, truncated: false);
    }
    return FsListResult.fromJson(map);
  }

  static Future<FsReadResult> readText(
    ConnectionService conn, {
    required String path,
    String workspaceId = '',
  }) async {
    final params = FsReadParams()
      ..path = path
      ..encoding = 'text'
      ..workspaceId = workspaceId.isEmpty ? null : workspaceId;
    final raw = await conn.request(Methods.fsRead, params);
    return FsReadResult.fromJson(raw as Map<String, dynamic>);
  }

  static Future<FsReadResult> readBase64(
    ConnectionService conn, {
    required String path,
    String workspaceId = '',
  }) async {
    final params = FsReadParams()
      ..path = path
      ..encoding = 'base64'
      ..workspaceId = workspaceId.isEmpty ? null : workspaceId;
    final raw = await conn.request(Methods.fsRead, params);
    return FsReadResult.fromJson(raw as Map<String, dynamic>);
  }

  static Future<List<FileMatch>> search(
    ConnectionService conn, {
    required String query,
    String workspaceId = '',
    int limit = 50,
  }) async {
    final params = FilesSearchParams()
      ..query = query
      ..workspaceId = workspaceId.isEmpty ? null : workspaceId
      ..limit = limit;
    final raw = await conn.request(Methods.filesSearch, params);
    final map = raw as Map<String, dynamic>;
    final files = map['files'];
    if (files is! List) return [];
    return files
        .whereType<Map<String, dynamic>>()
        .map(FileMatch.fromJson)
        .toList();
  }

  static Future<String> upload(
    ConnectionService conn, {
    required String path,
    required String dir,
    String workspaceId = '',
    void Function(TransferProgress)? onProgress,
    TransferSignal? signal,
  }) async {
    final name = FileKit.nameFromPath(path);
    final file = File(path);
    if (!await file.exists()) {
      throw RpcError('FILE_NOT_FOUND', '文件不存在');
    }
    final bytes = await file.readAsBytes();
    final size = bytes.length;
    if (size > _maxUploadBytes) {
      throw RpcError('FILE_TOO_LARGE', '文件超过 20MB');
    }

    final mimeType = FileKit.mimeOf(name);
    final begin = UploadBeginParams()
      ..name = name
      ..size = size
      ..dir = dir
      ..mimeType = mimeType
      ..workspaceId = workspaceId.isEmpty ? null : workspaceId;
    final beginRaw = await conn.request(Methods.uploadBegin, begin);
    final session = UploadBeginResult.fromJson(beginRaw as Map<String, dynamic>);

    // 必须按 PC 端下发的 chunkSize 切片，否则分块索引/校验会不一致。
    final chunkSize = session.chunkSize > 0 ? session.chunkSize : 256 * 1024;
    final totalChunks = size == 0 ? 1 : ((size + chunkSize - 1) ~/ chunkSize);
    final progress = TransferProgress()
      ..totalBytes = size
      ..totalChunks = totalChunks;

    var index = 0;
    for (var offset = 0; offset < size; offset += chunkSize) {
      if (signal?.canceled == true) {
        throw RpcError('CANCELED', '已取消上传');
      }
      final end = math.min(offset + chunkSize, size);
      final chunkBytes = bytes.sublist(offset, end);

      final uploadChunk = UploadChunkParams()
        ..uploadId = session.uploadId
        ..index = index
        ..data = base64.encode(chunkBytes)
        ..workspaceId = workspaceId.isEmpty ? null : workspaceId;

      await conn.request(Methods.uploadChunk, uploadChunk, 60000);

      index++;
      progress.receivedChunks = index;
      progress.receivedBytes = end;
      onProgress?.call(progress);
    }

    final md5Hex = md5.convert(bytes).toString();
    final end = UploadEndParams()
      ..uploadId = session.uploadId
      ..checksum = md5Hex
      ..workspaceId = workspaceId.isEmpty ? null : workspaceId;
    final endRaw = await conn.request(Methods.uploadEnd, end, 120000);
    final endResult = UploadEndResult.fromJson(endRaw as Map<String, dynamic>);
    return endResult.path;
  }

  static Future<PromptAttachment> stage(
    ConnectionService conn, {
    required String path,
    void Function(TransferProgress)? onProgress,
    TransferSignal? signal,
  }) async {
    final name = FileKit.nameFromPath(path);
    final mimeType = FileKit.mimeOf(name);
    final file = File(path);
    if (!await file.exists()) {
      throw RpcError('FILE_NOT_FOUND', '文件不存在');
    }
    final bytes = await file.readAsBytes();
    final size = bytes.length;
    if (size > _maxUploadBytes) {
      throw RpcError('FILE_TOO_LARGE', '单个文件不能超过 20MB');
    }

    final begin = AttachmentBeginParams()
      ..name = name
      ..size = size
      ..mimeType = mimeType;
    final beginRaw = await conn.request(Methods.stageBegin, begin);
    final session = AttachmentBeginResult.fromJson(beginRaw as Map<String, dynamic>);

    final chunkSize = session.chunkSize > 0 ? session.chunkSize : 256 * 1024;
    final totalChunks = size == 0 ? 1 : ((size + chunkSize - 1) ~/ chunkSize);
    final progress = TransferProgress()
      ..totalBytes = size
      ..totalChunks = totalChunks;

    var index = 0;
    for (var offset = 0; offset < size; offset += chunkSize) {
      if (signal?.canceled == true) {
        throw RpcError('CANCELED', '已取消上传');
      }
      final end = math.min(offset + chunkSize, size);
      final chunkBytes = bytes.sublist(offset, end);

      final chunk = UploadChunkParams()
        ..uploadId = session.uploadId
        ..index = index
        ..data = base64.encode(chunkBytes);
      await conn.request(Methods.stageChunk, chunk, 60000);

      index++;
      progress.receivedChunks = index;
      progress.receivedBytes = end;
      onProgress?.call(progress);
    }

    final md5Hex = md5.convert(bytes).toString();
    final commit = AttachmentCommitParams()
      ..uploadId = session.uploadId
      ..checksum = md5Hex;
    final commitRaw = await conn.request(Methods.stageCommit, commit, 120000);
    final commitResult = AttachmentCommitResult.fromJson(commitRaw as Map<String, dynamic>);

    return PromptAttachment()
      ..path = commitResult.path
      ..name = name
      ..mimeType = mimeType;
  }
}
