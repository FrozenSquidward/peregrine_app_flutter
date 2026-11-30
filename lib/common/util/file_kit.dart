import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// 文件工具：MD5、Base64、沙箱读写。仅做无状态封装。
class FileKit {
  /// 计算文件的 MD5（十六进制小写）。
  static Future<String> md5OfFile(String path) async {
    final File file = File(path);
    final List<int> bytes = await file.readAsBytes();
    final Digest digest = md5.convert(bytes);
    return toHex(digest.bytes);
  }

  /// 计算文件的 MD5（同步版本，大文件请用异步版本）。
  static String md5OfFileSync(String path) {
    final File file = File(path);
    final List<int> bytes = file.readAsBytesSync();
    final Digest digest = md5.convert(bytes);
    return toHex(digest.bytes);
  }

  /// 字节数组转十六进制小写字符串。
  static String toHex(List<int> bytes) {
    final StringBuffer hex = StringBuffer();
    for (final int value in bytes) {
      final String s = value.toRadixString(16);
      hex.write(s.length == 1 ? '0$s' : s);
    }
    return hex.toString();
  }

  /// Base64 解码。
  static Uint8List decodeBase64(String text) {
    return base64.decode(text);
  }

  /// Base64 编码。
  static String encodeBase64(List<int> bytes) {
    return base64.encode(bytes);
  }

  /// 判断路径是否存在。
  static bool exists(String path) {
    try {
      return File(path).existsSync();
    } catch (_) {
      return false;
    }
  }

  /// 获取文件大小（字节）。
  static int sizeOf(String path) {
    try {
      return File(path).lengthSync();
    } catch (_) {
      return 0;
    }
  }

  /// 递归创建目录（已存在时忽略）。
  static Future<void> ensureDir(String dir) async {
    try {
      final Directory directory = Directory(dir);
      if (!await directory.exists()) {
        await directory.create(recursive: true);
      }
    } catch (_) {
      try {
        await Directory(dir).create(recursive: true);
      } catch (_) {}
    }
  }

  /// 递归创建目录（同步版本）。
  static void ensureDirSync(String dir) {
    try {
      final Directory directory = Directory(dir);
      if (!directory.existsSync()) {
        directory.createSync(recursive: true);
      }
    } catch (_) {
      try {
        Directory(dir).createSync(recursive: true);
      } catch (_) {}
    }
  }

  /// 读取文件文本内容（限制最大字节数）。
  static Future<String?> readText(String path, int maxBytes) async {
    try {
      final File file = File(path);
      final int size = await file.length();
      if (size > maxBytes) return null;
      final Uint8List bytes = await file.readAsBytes();
      return utf8.decode(bytes);
    } catch (_) {
      return null;
    }
  }

  /// 从 URI 中取文件名（去掉查询串并解码）。
  static String nameFromUri(String uri) {
    final int queryIndex = uri.indexOf('?');
    final String clean = queryIndex >= 0 ? uri.substring(0, queryIndex) : uri;
    final int slash = clean.lastIndexOf('/');
    final String raw = slash >= 0 ? clean.substring(slash + 1) : clean;
    try {
      return Uri.decodeComponent(raw);
    } catch (_) {
      return raw;
    }
  }

  /// 文本判定：MIME 可能为 application/octet-stream，需按扩展名兜底。
  static bool isTextName(String name, String mime) {
    if (mime.startsWith('text/')) return true;
    if (mime.contains('json') || mime.contains('javascript')) return true;
    if (mime.contains('xml') || mime.contains('yaml')) return true;
    if (mime.contains('typescript')) return true;
    final int dot = name.lastIndexOf('.');
    if (dot < 0) return false;
    final String ext = name.substring(dot).toLowerCase();
    return const [
      '.txt', '.md', '.markdown', '.json', '.jsonc', '.yaml', '.yml', '.toml',
      '.ini', '.csv', '.log', '.js', '.mjs', '.cjs', '.ts', '.tsx', '.jsx',
      '.css', '.scss', '.html', '.xml', '.svg', '.sh', '.ps1', '.java', '.kt',
      '.py', '.go', '.rs', '.c', '.h', '.cpp', '.hpp', '.cs', '.rb', '.php',
      '.sql', '.env', '.gitignore', '.gitattributes', '.bat', '.cmd',
      '.gradle', '.properties'
    ].contains(ext);
  }

  /// 图片判定（svg 归为文本，可复制源码）。
  static bool isImageName(String name, String mime) {
    if (mime.startsWith('image/') && mime != 'image/svg+xml') return true;
    final int dot = name.lastIndexOf('.');
    if (dot < 0) return false;
    final String ext = name.substring(dot).toLowerCase();
    return const ['.png', '.jpg', '.jpeg', '.gif', '.webp', '.bmp'].contains(ext);
  }

  /// 扩展名 → MIME（上传时声明，PC 端透传）。
  static String mimeOf(String name) {
    final int dot = name.lastIndexOf('.');
    final String ext = dot >= 0 ? name.substring(dot).toLowerCase() : '';
    if (ext == '.md' || ext == '.markdown') return 'text/markdown';
    if (ext == '.txt' || ext == '.log') return 'text/plain';
    if (ext == '.json' || ext == '.jsonc') return 'application/json';
    if (ext == '.csv') return 'text/csv';
    if (ext == '.html' || ext == '.htm') return 'text/html';
    if (ext == '.css') return 'text/css';
    if (ext == '.js' || ext == '.mjs') return 'text/javascript';
    if (ext == '.ts' || ext == '.tsx') return 'text/typescript';
    if (ext == '.xml') return 'text/xml';
    if (ext == '.yaml' || ext == '.yml') return 'text/yaml';
    if (ext == '.png') return 'image/png';
    if (ext == '.jpg' || ext == '.jpeg') return 'image/jpeg';
    if (ext == '.gif') return 'image/gif';
    if (ext == '.webp') return 'image/webp';
    if (ext == '.svg') return 'image/svg+xml';
    if (ext == '.pdf') return 'application/pdf';
    if (ext == '.docx') return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
    if (ext == '.xlsx') return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
    if (ext == '.pptx') return 'application/vnd.openxmlformats-officedocument.presentationml.presentation';
    if (ext == '.doc') return 'application/msword';
    if (ext == '.xls') return 'application/vnd.ms-excel';
    if (ext == '.ppt') return 'application/vnd.ms-powerpoint';
    if (ext == '.zip') return 'application/zip';
    if (ext == '.7z') return 'application/x-7z-compressed';
    if (ext == '.rar') return 'application/vnd.rar';
    return 'application/octet-stream';
  }

  /// 从文件路径中提取文件名（兼容 Windows / Unix 分隔符）。
  static String nameFromPath(String path) {
    final String clean = path.replaceAll('\\', '/');
    final int slash = clean.lastIndexOf('/');
    return slash >= 0 ? clean.substring(slash + 1) : clean;
  }

  /// 删除文件（如果存在）。忽略所有异常。
  static Future<void> deleteIfExists(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  /// 删除文件（同步版本，忽略异常）。
  static void deleteIfExistsSync(String path) {
    try {
      final file = File(path);
      if (file.existsSync()) {
        file.deleteSync();
      }
    } catch (_) {}
  }
}
