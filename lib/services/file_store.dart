/**
 * 文件本地存储（SQLite）：下载索引、断点续传进度、离线目录缓存。
 * 对应 HarmonyOS entry/src/main/ets/services/file-store.ets
 *
 * HarmonyOS RDB → Flutter sqflite
 */

import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as path;

import '../common/log/logger.dart';

const String _dbName = 'dsh_files.db';

const String _sqlIndex = '''
CREATE TABLE IF NOT EXISTS download_index (
  device_id TEXT NOT NULL,
  workspace_id TEXT NOT NULL,
  rel_path TEXT NOT NULL,
  remote_path TEXT NOT NULL,
  remote_file_id TEXT NOT NULL,
  remote_mtime INTEGER NOT NULL,
  remote_size INTEGER NOT NULL,
  downloaded_at INTEGER NOT NULL,
  checksum TEXT NOT NULL DEFAULT '',
  size INTEGER NOT NULL,
  PRIMARY KEY (device_id, workspace_id, rel_path)
)
''';

const String _sqlProgress = '''
CREATE TABLE IF NOT EXISTS download_progress (
  device_id TEXT NOT NULL,
  workspace_id TEXT NOT NULL,
  remote_path TEXT NOT NULL,
  remote_file_id TEXT NOT NULL,
  total_chunks INTEGER NOT NULL,
  done_chunks INTEGER NOT NULL,
  temp_path TEXT NOT NULL,
  updated_at INTEGER NOT NULL,
  PRIMARY KEY (device_id, workspace_id, remote_path)
)
''';

const String _sqlDir = '''
CREATE TABLE IF NOT EXISTS dir_cache (
  device_id TEXT NOT NULL,
  workspace_id TEXT NOT NULL,
  dir_path TEXT NOT NULL,
  payload TEXT NOT NULL,
  fetched_at INTEGER NOT NULL,
  PRIMARY KEY (device_id, workspace_id, dir_path)
)
''';

class DownloadIndexEntry {
  String deviceId = '';
  String workspaceId = '';
  String relPath = '';
  String remotePath = '';
  String remoteFileId = '';
  int remoteMtime = 0;
  int remoteSize = 0;
  int downloadedAt = 0;
  String checksum = '';
  int size = 0;

  DownloadIndexEntry();

  Map<String, dynamic> toMap() => {
        'device_id': deviceId,
        'workspace_id': workspaceId,
        'rel_path': relPath,
        'remote_path': remotePath,
        'remote_file_id': remoteFileId,
        'remote_mtime': remoteMtime,
        'remote_size': remoteSize,
        'downloaded_at': downloadedAt,
        'checksum': checksum,
        'size': size,
      };

  factory DownloadIndexEntry.fromMap(Map<String, dynamic> m) => DownloadIndexEntry()
    ..deviceId = m['device_id'] as String? ?? ''
    ..workspaceId = m['workspace_id'] as String? ?? ''
    ..relPath = m['rel_path'] as String? ?? ''
    ..remotePath = m['remote_path'] as String? ?? ''
    ..remoteFileId = m['remote_file_id'] as String? ?? ''
    ..remoteMtime = (m['remote_mtime'] as num?)?.toInt() ?? 0
    ..remoteSize = (m['remote_size'] as num?)?.toInt() ?? 0
    ..downloadedAt = (m['downloaded_at'] as num?)?.toInt() ?? 0
    ..checksum = m['checksum'] as String? ?? ''
    ..size = (m['size'] as num?)?.toInt() ?? 0;
}

class DownloadProgressEntry {
  String deviceId = '';
  String workspaceId = '';
  String remotePath = '';
  String remoteFileId = '';
  int totalChunks = 0;
  int doneChunks = 0;
  String tempPath = '';
  int updatedAt = 0;

  DownloadProgressEntry();

  Map<String, dynamic> toMap() => {
        'device_id': deviceId,
        'workspace_id': workspaceId,
        'remote_path': remotePath,
        'remote_file_id': remoteFileId,
        'total_chunks': totalChunks,
        'done_chunks': doneChunks,
        'temp_path': tempPath,
        'updated_at': updatedAt,
      };

  factory DownloadProgressEntry.fromMap(Map<String, dynamic> m) => DownloadProgressEntry()
    ..deviceId = m['device_id'] as String? ?? ''
    ..workspaceId = m['workspace_id'] as String? ?? ''
    ..remotePath = m['remote_path'] as String? ?? ''
    ..remoteFileId = m['remote_file_id'] as String? ?? ''
    ..totalChunks = (m['total_chunks'] as num?)?.toInt() ?? 0
    ..doneChunks = (m['done_chunks'] as num?)?.toInt() ?? 0
    ..tempPath = m['temp_path'] as String? ?? ''
    ..updatedAt = (m['updated_at'] as num?)?.toInt() ?? 0;
}

class FileStore {
  static Database? _db;
  static Future<Database>? _opening;

  static Future<void> init() async {
    await _getDb();
  }

  static Future<Database> _getDb() async {
    if (_db != null) return _db!;
    if (_opening != null) return _opening!;
    _opening = _open().timeout(const Duration(seconds: 10));
    final db = await _opening!;
    _opening = null;
    return db;
  }

  static Future<Database> _open() async {
    final dbPath = await getDatabasesPath();
    final fullPath = path.join(dbPath, _dbName);
    final db = await openDatabase(
      fullPath,
      onCreate: (db, version) async {
        await db.execute(_sqlIndex);
        await db.execute(_sqlProgress);
        await db.execute(_sqlDir);
        Log.info('FileStore', '本地文件库已就绪');
      },
      onOpen: (db) async {
        await db.execute(_sqlIndex);
        await db.execute(_sqlProgress);
        await db.execute(_sqlDir);
      },
      version: 1,
    );
    _db = db;
    return db;
  }

  // ---------------- 下载索引 ----------------

  static Future<DownloadIndexEntry?> getIndex(String deviceId, String workspaceId, String relPath) async {
    final db = await _getDb();
    final rows = await db.query(
      'download_index',
      where: 'device_id = ? AND workspace_id = ? AND rel_path = ?',
      whereArgs: [deviceId, workspaceId, relPath],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return DownloadIndexEntry.fromMap(rows.first);
  }

  static Future<List<DownloadIndexEntry>> listIndex(String deviceId, String workspaceId) async {
    final db = await _getDb();
    final rows = await db.query(
      'download_index',
      where: 'device_id = ? AND workspace_id = ?',
      whereArgs: [deviceId, workspaceId],
    );
    return rows.map(DownloadIndexEntry.fromMap).toList();
  }

  static Future<void> saveIndex(DownloadIndexEntry entry) async {
    final db = await _getDb();
    await db.insert(
      'download_index',
      entry.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  static Future<void> removeIndex(String deviceId, String workspaceId, String relPath) async {
    final db = await _getDb();
    await db.delete(
      'download_index',
      where: 'device_id = ? AND workspace_id = ? AND rel_path = ?',
      whereArgs: [deviceId, workspaceId, relPath],
    );
  }

  // ---------------- 续传进度 ----------------

  static Future<DownloadProgressEntry?> getProgress(String deviceId, String workspaceId, String remotePath) async {
    final db = await _getDb();
    final rows = await db.query(
      'download_progress',
      where: 'device_id = ? AND workspace_id = ? AND remote_path = ?',
      whereArgs: [deviceId, workspaceId, remotePath],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return DownloadProgressEntry.fromMap(rows.first);
  }

  static Future<void> saveProgress(DownloadProgressEntry entry) async {
    final db = await _getDb();
    await db.insert(
      'download_progress',
      entry.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  static Future<void> clearProgress(String deviceId, String workspaceId, String remotePath) async {
    final db = await _getDb();
    await db.delete(
      'download_progress',
      where: 'device_id = ? AND workspace_id = ? AND remote_path = ?',
      whereArgs: [deviceId, workspaceId, remotePath],
    );
  }

  // ---------------- 目录缓存 ----------------

  static Future<void> saveDir(String deviceId, String workspaceId, String dirPath, String payload) async {
    final db = await _getDb();
    await db.insert(
      'dir_cache',
      {
        'device_id': deviceId,
        'workspace_id': workspaceId,
        'dir_path': dirPath,
        'payload': payload,
        'fetched_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  static Future<String?> loadDir(String deviceId, String workspaceId, String dirPath) async {
    final db = await _getDb();
    final rows = await db.query(
      'dir_cache',
      columns: ['payload'],
      where: 'device_id = ? AND workspace_id = ? AND dir_path = ?',
      whereArgs: [deviceId, workspaceId, dirPath],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['payload'] as String?;
  }
}
