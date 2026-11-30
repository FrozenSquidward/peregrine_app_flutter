/**
 * 审批历史（SQLite approval_history）：按 device_id 隔离，保留最近 200 条。
 * 对应 HarmonyOS entry/src/main/ets/services/approval-store.ets
 *
 * HarmonyOS RDB → Flutter sqflite
 */

import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as path;

import '../common/log/logger.dart';

const String _dbName = 'dsh_approvals.db';
const int _maxPerDevice = 200;

const String _sqlCreate = '''
CREATE TABLE IF NOT EXISTS approval_history (
  device_id TEXT NOT NULL,
  approval_id TEXT NOT NULL,
  session_id TEXT NOT NULL,
  tool_name TEXT NOT NULL,
  risk TEXT NOT NULL,
  args_json TEXT NOT NULL,
  requested_at INTEGER NOT NULL,
  expires_at INTEGER NOT NULL,
  outcome TEXT NOT NULL,
  by TEXT NOT NULL,
  answered_at INTEGER NOT NULL,
  PRIMARY KEY (device_id, approval_id)
)
''';

class ApprovalRecord {
  String deviceId = '';
  String approvalId = '';
  String sessionId = '';
  String toolName = '';
  String risk = '';
  String argsJson = '';
  int requestedAt = 0;
  int expiresAt = 0;
  String outcome = '';
  String by = '';
  int answeredAt = 0;

  ApprovalRecord();

  Map<String, dynamic> toMap() => {
        'device_id': deviceId,
        'approval_id': approvalId,
        'session_id': sessionId,
        'tool_name': toolName,
        'risk': risk,
        'args_json': argsJson,
        'requested_at': requestedAt,
        'expires_at': expiresAt,
        'outcome': outcome,
        'by': by,
        'answered_at': answeredAt,
      };

  factory ApprovalRecord.fromMap(Map<String, dynamic> map) => ApprovalRecord()
    ..deviceId = map['device_id'] as String? ?? ''
    ..approvalId = map['approval_id'] as String? ?? ''
    ..sessionId = map['session_id'] as String? ?? ''
    ..toolName = map['tool_name'] as String? ?? ''
    ..risk = map['risk'] as String? ?? ''
    ..argsJson = map['args_json'] as String? ?? ''
    ..requestedAt = (map['requested_at'] as num?)?.toInt() ?? 0
    ..expiresAt = (map['expires_at'] as num?)?.toInt() ?? 0
    ..outcome = map['outcome'] as String? ?? ''
    ..by = map['by'] as String? ?? ''
    ..answeredAt = (map['answered_at'] as num?)?.toInt() ?? 0;
}

class ApprovalStore {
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
        await db.execute(_sqlCreate);
        Log.info('ApprovalStore', '审批历史库已就绪');
      },
      onOpen: (db) async {
        await db.execute(_sqlCreate);
      },
      version: 1,
    );
    _db = db;
    return db;
  }

  static Future<void> upsert(ApprovalRecord record) async {
    final db = await _getDb();
    await db.insert(
      'approval_history',
      record.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await _prune(db, record.deviceId);
  }

  static Future<List<ApprovalRecord>> list(String deviceId, {int limit = _maxPerDevice}) async {
    final db = await _getDb();
    final rows = await db.query(
      'approval_history',
      where: 'device_id = ?',
      whereArgs: [deviceId],
      orderBy: 'requested_at DESC',
      limit: limit,
    );
    return rows.map(ApprovalRecord.fromMap).toList();
  }

  static Future<ApprovalRecord?> get(String deviceId, String approvalId) async {
    final db = await _getDb();
    final rows = await db.query(
      'approval_history',
      where: 'device_id = ? AND approval_id = ?',
      whereArgs: [deviceId, approvalId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return ApprovalRecord.fromMap(rows.first);
  }

  static Future<void> _prune(Database db, String deviceId) async {
    await db.execute('''
      DELETE FROM approval_history WHERE device_id = ? AND approval_id NOT IN (
        SELECT approval_id FROM approval_history WHERE device_id = ?
        ORDER BY requested_at DESC LIMIT $_maxPerDevice
      )
    ''', [deviceId, deviceId]);
  }
}
