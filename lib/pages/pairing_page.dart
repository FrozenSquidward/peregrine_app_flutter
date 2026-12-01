// 对应 HarmonyOS: entry/src/main/ets/pages/PairingPage.ets
// PIN / nonce 手动配对页面。

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../common/theme/tokens.dart';
import '../common/util/format.dart';
import '../main.dart' show connectionService, appState;
import '../model/device.dart';
import '../model/pairing.dart';
import '../network/protocol_models.dart';
import '../services/pairing_service.dart';

/// 手动输入地址 + PIN / nonce 配对页。
class PairingPage extends StatefulWidget {
  final PairingParam? initial;

  const PairingPage({super.key, this.initial});

  @override
  State<PairingPage> createState() => _PairingPageState();
}

class _PairingPageState extends State<PairingPage> {
  static const MethodChannel _deviceInfoChannel =
      MethodChannel('peregrine/device_info');

  late final TextEditingController _endpointCtrl;
  late final TextEditingController _aliasCtrl;
  late final TextEditingController _deviceNameCtrl;
  late final TextEditingController _pinCtrl;

  String _nonce = '';
  bool _submitting = false;
  String _errorMessage = '';

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _endpointCtrl = TextEditingController(text: initial?.endpoint ?? '');
    _deviceNameCtrl = TextEditingController(text: 'Flutter');
    if (initial?.nonce != null && initial!.nonce.isNotEmpty) {
      _nonce = initial.nonce;
    }
    _aliasCtrl = TextEditingController();
    _pinCtrl = TextEditingController();
    _prefillDeviceName();
  }

  /// 用系统型号作为默认名称，便于在 PC 端区分不同设备。
  Future<void> _prefillDeviceName() async {
    String name = '';
    try {
      name = (await _deviceInfoChannel.invokeMethod<String>('getDeviceName'))
              ?.trim() ??
          '';
    } catch (_) {
      // 非 Android 或调用失败时保留默认值。
    }
    if (!mounted || name.isEmpty) return;
    if (_deviceNameCtrl.text.trim() != 'Flutter' &&
        _deviceNameCtrl.text.trim().isNotEmpty) {
      return;
    }
    setState(() => _deviceNameCtrl.text = name);
  }

  @override
  void dispose() {
    _endpointCtrl.dispose();
    _aliasCtrl.dispose();
    _deviceNameCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isNonce = _nonce.isNotEmpty;
    return Scaffold(
      backgroundColor: Tokens.bgBase,
      appBar: AppBar(
        title: Text(isNonce ? '扫码配对' : '手动输入地址'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            Tokens.pagePadding,
            8,
            Tokens.pagePadding,
            24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isNonce)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 12),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Tokens.brandSoft,
                          borderRadius: BorderRadius.circular(Tokens.radiusTag),
                        ),
                        child: Text(
                          '扫码配对',
                          style: TextStyle(
                            fontSize: Tokens.fontSizeCaption,
                            color: Tokens.brandPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '二维码有效期内单次使用',
                        style: TextStyle(
                          fontSize: Tokens.fontSizeCaption,
                          color: Tokens.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),

              _fieldTitle('PC 端地址'),
              _textField(
                controller: _endpointCtrl,
                hint: 'ws://192.168.1.10:8787/api/mobile.mux',
              ),

              _fieldTitle('设备别名（选填）'),
              _textField(
                controller: _aliasCtrl,
                hint: '例如：家里的台式机',
              ),

              _fieldTitle('本机名称'),
              _textField(
                controller: _deviceNameCtrl,
                hint: '设备名称',
              ),

              if (!isNonce) ...[
                _fieldTitle('配对 PIN'),
                _textField(
                  controller: _pinCtrl,
                  hint: '6 位数字 PIN',
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  fontSize: 20,
                  letterSpacing: 8,
                ),
              ],

              if (_errorMessage.isNotEmpty)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 12),
                  child: Text(
                    _errorMessage,
                    style: TextStyle(
                      fontSize: Tokens.fontSizeBodyS,
                      color: Tokens.stateDanger,
                    ),
                  ),
                ),

              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: _submitting ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor:
                        _submitting ? Tokens.brandSoft : Tokens.brandPrimary,
                    disabledBackgroundColor: Tokens.brandSoft,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(Tokens.radiusButton),
                    ),
                  ),
                  child: Text(_submitting ? '正在连接…' : '连接并配对'),
                ),
              ),

              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(top: 12),
                child: Text(
                  isNonce
                      ? '二维码由 PC 端生成，扫码后自动完成配对，无需输入 PIN。'
                      : '在 PC 端执行 dsh mobile-pair --pin 获取 6 位 PIN，5 分钟内有效。',
                  style: TextStyle(
                    fontSize: Tokens.fontSizeCaption,
                    color: Tokens.textTertiary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fieldTitle(String title) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 20),
      child: Text(
        title,
        style: TextStyle(
          fontSize: Tokens.fontSizeCaption,
          color: Tokens.textTertiary,
        ),
      ),
    );
  }

  Widget _textField({
    required TextEditingController controller,
    required String hint,
    TextInputType keyboardType = TextInputType.text,
    int? maxLength,
    double fontSize = Tokens.fontSizeBody,
    double letterSpacing = 0,
  }) {
    return Container(
      height: 48,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Tokens.bgInput,
        borderRadius: BorderRadius.circular(Tokens.radiusButton),
      ),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        maxLength: maxLength,
        style: TextStyle(
          fontSize: fontSize,
          color: Tokens.textPrimary,
          letterSpacing: letterSpacing,
        ),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(color: Tokens.textTertiary),
          counterText: '',
          border: InputBorder.none,
          contentPadding: EdgeInsets.zero,
          isDense: true,
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final check = checkEndpoint(
      _endpointCtrl.text,
      allowInsecureWs: appState.allowInsecureWs,
    );
    if (!check.ok) {
      setState(() {
        _errorMessage = check.message;
      });
      return;
    }
    if (_nonce.isEmpty && !RegExp(r'^\d{6}$').hasMatch(_pinCtrl.text)) {
      setState(() {
        _errorMessage = '请输入 6 位数字 PIN';
      });
      return;
    }
    if (_deviceNameCtrl.text.trim().isEmpty) {
      setState(() {
        _errorMessage = '本机名称不能为空';
      });
      return;
    }

    setState(() {
      _submitting = true;
      _errorMessage = '';
    });

    try {
      final DeviceRecord record = await PairingService.pair(
        endpoint: check.normalized,
        pin: _nonce.isEmpty ? _pinCtrl.text : '',
        nonce: _nonce,
        alias: _aliasCtrl.text.trim(),
        deviceName: _deviceNameCtrl.text.trim(),
        connection: connectionService,
      );
      if (!mounted) return;
      final name = record.pcName.isNotEmpty ? record.pcName : record.deviceName;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已添加 $name')),
      );
      Navigator.of(context).pop();
    } catch (err) {
      final rpc = err is RpcError ? err : RpcError('INTERNAL_ERROR', err.toString());
      final code = rpc.code;
      final detail = rpc.message;
      final text = detail.isNotEmpty && code != 'PAIR_NONCE_INVALID'
          ? '${errorText(code)}（$detail）'
          : errorText(code);
      if (!mounted) return;
      setState(() {
        _errorMessage = text;
      });
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
        });
      }
    }
  }
}
