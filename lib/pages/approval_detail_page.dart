/**
 * 审批详情页：倒计时、脱敏参数、批准/拒绝（高风险需生物识别）、终态展示。
 * 对应 HarmonyOS: entry/src/main/ets/pages/ApprovalDetailPage.ets
 */

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:peregrine_app_flutter/common/theme/tokens.dart';
import 'package:peregrine_app_flutter/providers/app_state.dart';
import 'package:peregrine_app_flutter/services/approval_service.dart';
import 'package:peregrine_app_flutter/widgets/svg_icon.dart';

class ApprovalDetailPage extends StatefulWidget {
  final String approvalId;

  const ApprovalDetailPage({super.key, required this.approvalId});

  @override
  State<ApprovalDetailPage> createState() => _ApprovalDetailPageState();
}

class _ApprovalDetailPageState extends State<ApprovalDetailPage> {
  Timer? _timer;
  bool _closing = false;

  bool _exists = false;
  bool _terminal = false;
  String _toolName = '';
  String _risk = '';
  String _sessionId = '';
  String _argsText = '';
  int _expiresAt = 0;
  String _outcome = '';
  String _by = '';
  bool _submitting = false;
  int _now = DateTime.now().millisecondsSinceEpoch;
  String _message = '';
  bool _remember = false;
  late final AppState _appState;

  @override
  void initState() {
    super.initState();
    _appState = context.read<AppState>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _appState.setApprovalOpen(true);
      _reload();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        setState(() {
          _now = DateTime.now().millisecondsSinceEpoch;
          if (!_terminal && _expiresAt > 0 && _now >= _expiresAt) {
            _reload();
          }
        });
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _appState.setApprovalOpen(false);
    super.dispose();
  }

  Future<void> _reload() async {
    final pending = ApprovalService.find(widget.approvalId);
    if (pending != null &&
        DateTime.now().millisecondsSinceEpoch < pending.expiresAt) {
      setState(() {
        _exists = true;
        _terminal = false;
        _toolName = pending.toolName;
        _risk = pending.risk;
        _sessionId = pending.sessionId;
        _argsText = _encodeArgs(pending.args);
        _expiresAt = pending.expiresAt;
        _message = '';
      });
      return;
    }

    final deviceId = context.read<AppState>().currentDeviceId;
    final record = await ApprovalService.historyItem(deviceId, widget.approvalId);
    if (record != null) {
      setState(() {
        _exists = true;
        _terminal = true;
        _toolName = record.toolName;
        _risk = record.risk;
        _sessionId = record.sessionId;
        _argsText = record.argsJson;
        _outcome = record.outcome;
        _by = record.by;
        _message = '';
      });
      return;
    }

    setState(() {
      _exists = false;
      _message = '无法获取详情，请检查连接';
    });
  }

  String _encodeArgs(Map<String, dynamic> args) {
    try {
      return const JsonEncoder.withIndent('  ').convert(args);
    } catch (e) {
      return '';
    }
  }

  Future<void> _submit(bool approve) async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
    });
    try {
      final result = await ApprovalService.answer(
        widget.approvalId,
        approve,
        remember: _remember,
      );
      if (!mounted) return;
      if (result.ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(approve ? '已批准' : '已拒绝')),
        );
        _closeAfterSubmit();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(result.message.isEmpty ? '提交失败' : result.message)),
        );
        await _reload();
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('提交失败：$e')),
      );
      await _reload();
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
        });
      }
    }
  }

  void _closeAfterSubmit() {
    if (_closing) return;
    _closing = true;
    Future.delayed(const Duration(milliseconds: 350), () {
      if (mounted) Navigator.pop(context);
    });
  }

  int _remainingSeconds() {
    if (_terminal) return 0;
    return (((( _expiresAt - _now) / 1000).floor()).clamp(0, 1 << 31));
  }

  String _countdownText() {
    if (_terminal) return '';
    final seconds = _remainingSeconds();
    if (seconds <= 0) return '已超时';
    final minutes = seconds ~/ 60;
    final rest = seconds % 60;
    return '$minutes:${rest < 10 ? '0' : ''}$rest';
  }

  Color _countdownColor() {
    final seconds = _remainingSeconds();
    if (seconds < 20) return Tokens.stateDanger;
    if (seconds < 60) return Tokens.stateInvalid;
    return Tokens.textSecondary;
  }

  bool _canApprove() {
    return !_terminal && _remainingSeconds() > 0;
  }

  String _riskText() {
    if (_risk == 'high') return '高风险';
    if (_risk == 'medium') return '中风险';
    return '低风险';
  }

  Color _riskColor() {
    if (_risk == 'high') return Tokens.riskHigh;
    if (_risk == 'medium') return Tokens.riskMedium;
    return Tokens.riskLow;
  }

  String _terminalText() {
    final who = _by == 'app'
        ? '本机'
        : (_by == 'timeout' ? '超时' : 'PC 端');
    if (_outcome == 'approve') return '已由$who批准';
    if (_outcome == 'timeout') return '已超时，PC 端已自动拒绝';
    return '已由$who拒绝';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Tokens.bgBase,
      body: Column(
        children: [
          _buildHeader(),
          Expanded(child: _buildBody()),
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
                icon: SvgIcon(
                  name: 'ic_back.svg',
                  size: 24,
                  color: Tokens.textPrimary,
                ),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            Expanded(
              child: Text(
                '审批请求',
                style: TextStyle(
                  fontSize: Tokens.fontSizeH2,
                  fontWeight: FontWeight.w500,
                  color: Tokens.textPrimary,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            SizedBox(
              width: 60,
              height: 44,
              child: _countdownText().isEmpty
                  ? const SizedBox.shrink()
                  : Text(
                      _countdownText(),
                      style: TextStyle(
                        fontSize: Tokens.fontSizeBodyS,
                        color: _countdownColor(),
                      ),
                      textAlign: TextAlign.end,
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (!_exists) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _message.isNotEmpty ? _message : '无法获取详情，请检查连接',
              style: TextStyle(
                fontSize: Tokens.fontSizeBodyS,
                color: Tokens.textTertiary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            GestureDetector(
              onTap: _reload,
              child: Text(
                '重试',
                style: TextStyle(
                  fontSize: Tokens.fontSizeBodyS,
                  color: Tokens.brandPrimary,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        _buildCard(),
        Expanded(child: _buildArgs()),
        _buildActions(),
      ],
    );
  }

  Widget _buildCard() {
    return Container(
      margin: const EdgeInsets.only(
        left: Tokens.pagePadding,
        right: Tokens.pagePadding,
        top: 8,
      ),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Tokens.bgElevated,
        borderRadius: BorderRadius.circular(Tokens.radiusCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Tokens.bgCard,
                  borderRadius: BorderRadius.circular(Tokens.radiusTag),
                ),
                child: Text(
                  _riskText(),
                  style: TextStyle(
                    fontSize: Tokens.fontSizeCaption,
                    color: _riskColor(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _toolName.isNotEmpty ? _toolName : '未知工具',
                  style: TextStyle(
                    fontSize: Tokens.fontSizeBody,
                    color: Tokens.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          if (_sessionId.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '会话：${_sessionId.length > 8 ? _sessionId.substring(0, 8) : _sessionId}',
              style: TextStyle(
                fontSize: Tokens.fontSizeCaption,
                color: Tokens.textTertiary,
              ),
            ),
          ],
          if (_terminal) ...[
            const SizedBox(height: 10),
            Text(
              _terminalText(),
              style: TextStyle(
                fontSize: Tokens.fontSizeBodyS,
                color: _outcome == 'approve'
                    ? Tokens.stateOnline
                    : Tokens.stateDanger,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildArgs() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(
        horizontal: Tokens.pagePadding,
        vertical: 16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '参数',
            style: TextStyle(
              fontSize: Tokens.fontSizeCaption,
              color: Tokens.textTertiary,
            ),
          ),
          const SizedBox(height: 8),
          SelectableText(
            _argsText.isNotEmpty ? _argsText : '（无参数）',
            style: TextStyle(
              fontSize: Tokens.fontSizeMono,
              color: Tokens.textSecondary,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActions() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Tokens.pagePadding),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!_terminal)
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '本会话内不再询问',
                        style: TextStyle(
                          fontSize: Tokens.fontSizeBodyS,
                          color: Tokens.textPrimary,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        '含命令执行等高风险操作',
                        style: TextStyle(
                          fontSize: Tokens.fontSizeCaption,
                          color: Tokens.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _remember,
                  onChanged: _submitting
                      ? null
                      : (v) => setState(() => _remember = v),
                  activeThumbColor: Tokens.brandPrimary,
                ),
              ],
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: _terminal
                      ? OutlinedButton(
                          onPressed: () => Navigator.pop(context),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: Tokens.lineDivider),
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(Tokens.radiusButton),
                            ),
                          ),
                          child: Text(
                            '返回',
                            style: TextStyle(
                              fontSize: Tokens.fontSizeBody,
                              color: Tokens.textPrimary,
                            ),
                          ),
                        )
                      : ElevatedButton(
                          onPressed: _submitting
                              ? null
                              : () => _submit(false),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Tokens.bgInput,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(Tokens.radiusButton),
                            ),
                          ),
                          child: Text(
                            '拒绝',
                            style: TextStyle(
                              fontSize: Tokens.fontSizeBody,
                              color: Tokens.stateDanger,
                            ),
                          ),
                        ),
                ),
              ),
              if (!_terminal) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: ElevatedButton(
                      onPressed: (_canApprove() && !_submitting)
                          ? () => _submit(true)
                          : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor:
                            _canApprove() ? Tokens.brandPrimary : Tokens.bgInput,
                        disabledBackgroundColor: Tokens.bgInput,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(Tokens.radiusButton),
                        ),
                      ),
                      child: Text(
                        _submitting ? '提交中…' : '批准',
                        style: const TextStyle(
                          fontSize: Tokens.fontSizeBody,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
