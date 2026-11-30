/**
 * 审批服务：接收 approval.pending / resolved 通知、幂等去重、倒计时、
 * 高风险生物识别 + Ed25519 签名、写审批历史。
 * 对应 HarmonyOS entry/src/main/ets/services/approval-service.ets
 */

import 'dart:async';
import 'dart:convert';

import '../common/log/logger.dart';
import '../providers/app_state.dart';
import '../network/connection_service.dart';
import '../network/protocol_constants.dart';
import '../network/protocol_models.dart';
import 'approval_store.dart';
import 'biometric_service.dart';
import 'identity_service.dart';

class AnswerOutcome {
  bool ok = false;
  String code = '';
  String message = '';
}

class _PendingEntry {
  final PendingApproval approval;
  String deviceId = '';
  Timer? timer;
  _PendingEntry(this.approval);
}

class ApprovalService {
  static final Map<String, _PendingEntry> _entries = {};
  static void Function()? _unsubscribe;
  static final Set<String> _prompted = {};
  static AppState? _state;
  static ConnectionService? _conn;

  static void init({required AppState state, required ConnectionService conn}) {
    if (_unsubscribe != null) return;
    _state = state;
    _conn = conn;
    _unsubscribe = conn.onNotification((event, payload) {
      if (event == Notifications.approvalPending) {
        _onPending(PendingApproval.fromJson(payload as Map<String, dynamic>));
      } else if (event == Notifications.approvalResolved) {
        _onResolved(ApprovalResolved.fromJson(payload as Map<String, dynamic>));
      }
    });
    _publish();
  }

  static List<PendingApproval> pendingFor(String deviceId) {
    final list = _entries.values
        .where((e) => e.deviceId == deviceId)
        .where((e) => DateTime.now().millisecondsSinceEpoch < e.approval.expiresAt)
        .map((e) => e.approval)
        .toList()
      ..sort((a, b) => b.requestedAt.compareTo(a.requestedAt));
    return list;
  }

  static PendingApproval? find(String approvalId) {
    return _entries[approvalId]?.approval;
  }

  static Future<List<ApprovalRecord>> history(String deviceId) async {
    return ApprovalStore.list(deviceId);
  }

  static Future<ApprovalRecord?> historyItem(String deviceId, String approvalId) async {
    return ApprovalStore.get(deviceId, approvalId);
  }

  /// 提交裁决；高风险批准先做生物识别并附加签名。
  static Future<AnswerOutcome> answer(
    String approvalId,
    bool approve, {
    bool remember = false,
  }) async {
    final outcome = AnswerOutcome();
    final entry = _entries[approvalId];
    if (entry == null) {
      outcome.code = 'APPROVAL_ALREADY_RESOLVED';
      outcome.message = '该请求已处理';
      return outcome;
    }
    final answer = approve ? 'approve' : 'deny';
    final identity = await IdentityService.ensure();

    if (entry.approval.risk == 'high' && approve) {
      try {
        final passed = await BiometricService.authenticate('验证身份以批准高风险操作');
        if (!passed) {
          outcome.code = 'BIOMETRIC_CANCELED';
          outcome.message = '已取消生物识别';
          return outcome;
        }
      } catch (e) {
        outcome.code = 'BIOMETRIC_UNAVAILABLE';
        outcome.message = e.toString();
        return outcome;
      }
    }

    String signature = '';
    final issuedAt = DateTime.now().millisecondsSinceEpoch;
    try {
      signature = await IdentityService.sign(
        '$approvalId\n$answer\n${identity.deviceId}\n$issuedAt',
      );
    } catch (e) {
      Log.warn('Approval', '审批签名失败');
      outcome.code = 'SIGN_FAILED';
      outcome.message = '签名失败，请重试';
      return outcome;
    }

    final params = ApprovalAnswerParams()
      ..approvalId = approvalId
      ..answer = answer
      ..signature = signature
      ..issuedAt = issuedAt
      ..scope = (approve && remember) ? 'session' : null;

    final conn = _conn!;
    try {
      await conn.request(Methods.approvalAnswer, params);
      await _settle(approvalId, answer, 'app');
      outcome.ok = true;
      return outcome;
    } catch (error) {
      final rpcError = error is RpcError ? error : RpcError('INTERNAL_ERROR', '未知错误');
      final code = rpcError.code;
      if (code == 'APPROVAL_ALREADY_RESOLVED' ||
          code == 'APPROVAL_EXPIRED' ||
          code == 'APPROVAL_NOT_FOUND') {
        await _settle(approvalId, 'timeout', 'pc');
        outcome.ok = true;
        return outcome;
      }
      outcome.code = code;
      outcome.message = code == 'AUTH_FAILED' ? '签名校验失败，请重试' : '提交失败，请重试';
      return outcome;
    }
  }

  /// 前台恢复或审批页关闭后调用：空闲时重新唤起最旧的未决审批。
  static void resumePrompt() {
    _promptNextIfIdle();
  }

  static bool hasPending(String approvalId) => _entries.containsKey(approvalId);

  static void _promptNextIfIdle([String excludeId = '']) {
    if (_state?.approvalOpen == true) return;
    final next = _nextPendingId(excludeId);
    if (next.isEmpty) return;
    _prompted.add(next);
    final current = _state?.approvalPromptId;
    if (current == next) {
      _state?.setApprovalPromptId('');
      Future.delayed(Duration.zero, () {
        if (_state?.approvalOpen != true) {
          _state?.setApprovalPromptId(next);
        }
      });
      return;
    }
    _state?.setApprovalPromptId(next);
  }

  static String _nextPendingId(String excludeId) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final list = _entries.values
        .where((e) => e.approval.approvalId != excludeId)
        .where((e) => now < e.approval.expiresAt)
        .map((e) => e.approval)
        .toList();
    if (list.isEmpty) return '';
    list.sort((a, b) => a.requestedAt.compareTo(b.requestedAt));
    return list.first.approvalId;
  }

  static String _historyArgs(Map<String, dynamic> args) {
    String text;
    try {
      text = jsonEncode(args);
    } catch (e) {
      return '';
    }
    // 脱敏敏感字段
    final pattern = RegExp(
      r'("?(?:deviceToken|token|pin|nonce|secret|password|passwd|api[_-]?key|private[_-]?key)"?\s*[:=]\s*"?)[^",\s}]+',
      caseSensitive: false,
    );
    text = text.replaceAllMapped(pattern, (Match m) {
      final String prefix = m.group(1) ?? '';
      return '$prefix***"';
    });
    if (text.length > 4000) text = '${text.substring(0, 4000)}...';
    return text;
  }

  static Future<void> _record(_PendingEntry entry, String outcome, String by) async {
    final record = ApprovalRecord()
      ..deviceId = entry.deviceId
      ..approvalId = entry.approval.approvalId
      ..sessionId = entry.approval.sessionId
      ..toolName = entry.approval.toolName
      ..risk = entry.approval.risk
      ..argsJson = _historyArgs(entry.approval.args)
      ..requestedAt = entry.approval.requestedAt
      ..expiresAt = entry.approval.expiresAt
      ..outcome = outcome
      ..by = by
      ..answeredAt = DateTime.now().millisecondsSinceEpoch;
    try {
      await ApprovalStore.upsert(record);
    } catch (_) {
      Log.warn('Approval', '审批历史写入失败');
    }
  }

  static void _onPending(PendingApproval approval) {
    if (approval.approvalId.isEmpty) return;
    final deviceId = _state?.currentDeviceId ?? '';
    final previous = _entries[approval.approvalId];
    previous?.timer?.cancel();

    final entry = _PendingEntry(approval)
      ..deviceId = deviceId;

    // 到期兜底
    final ttl = (approval.expiresAt - DateTime.now().millisecondsSinceEpoch).clamp(0, 1 << 63);
    entry.timer = Timer(Duration(milliseconds: ttl), () {
      _settle(approval.approvalId, 'timeout', 'timeout');
    });
    _entries[approval.approvalId] = entry;

    final isNew = previous == null && !_prompted.contains(approval.approvalId);
    final isRepush = previous != null;
    final active = DateTime.now().millisecondsSinceEpoch < approval.expiresAt;
    if ((isNew || isRepush) && active) {
      _promptNextIfIdle();
    }
    _publish();
  }

  static void _onResolved(ApprovalResolved resolved) {
    if (resolved.approvalId.isEmpty) return;
    final entry = _entries[resolved.approvalId];
    if (entry == null) return;
    _settle(resolved.approvalId, resolved.answer, resolved.by);
  }

  static Future<void> _settle(String approvalId, String outcome, String by) async {
    final entry = _entries.remove(approvalId);
    if (entry != null) {
      entry.timer?.cancel();
      await _record(entry, outcome, by);
    }
    _prompted.remove(approvalId);
    if (_state?.approvalPromptId == approvalId) {
      _state?.setApprovalPromptId('');
    }
    _publish();
    _promptNextIfIdle();
  }

  static void _publish() {
    _state?.bumpApprovalRevision();
    _state?.updateApprovalPendingCount(_entries.length);
  }
}
