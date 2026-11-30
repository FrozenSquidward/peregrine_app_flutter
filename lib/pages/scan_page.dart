// 对应 HarmonyOS: entry/src/main/ets/pages/ScanPage.ets
// 扫码配对页：调用相机实时识别二维码，另提供手动输入兜底。

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../common/log/logger.dart';
import '../common/theme/tokens.dart';
import '../common/util/format.dart';
import '../main.dart' show appState;
import '../model/pairing.dart';
import 'pairing_page.dart';

class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  late final MobileScannerController _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: const [BarcodeFormat.qrCode],
    facing: CameraFacing.back,
  );

  bool _handling = false;
  String _errorMessage = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Tokens.bgBase,
      appBar: AppBar(
        title: const Text('扫描二维码'),
        backgroundColor: Tokens.bgBase,
        foregroundColor: Tokens.textPrimary,
        elevation: 0,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  Tokens.pagePadding,
                  12,
                  Tokens.pagePadding,
                  12,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(Tokens.radiusCard),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      MobileScanner(
                        controller: _controller,
                        onDetect: _onDetect,
                        errorBuilder: (context, error) => _errorView(error),
                        placeholderBuilder: (context) => Container(
                          color: Tokens.bgCard,
                          alignment: Alignment.center,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 28,
                                height: 28,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Tokens.brandPrimary,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                '正在启动相机…',
                                style: TextStyle(
                                  fontSize: Tokens.fontSizeBodyS,
                                  color: Tokens.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      // 取景框
                      Center(
                        child: IgnorePointer(
                          child: Container(
                            width: 220,
                            height: 220,
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.white70, width: 2),
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 16,
                        right: 16,
                        bottom: 16,
                        child: IgnorePointer(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '将 PC 端「移动访问」面板中的二维码放入取景框',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: Tokens.fontSizeBodyS,
                                  color: Colors.white,
                                  shadows: const [
                                    Shadow(color: Colors.black54, blurRadius: 4),
                                  ],
                                ),
                              ),
                              if (_errorMessage.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black54,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    _errorMessage,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: Tokens.fontSizeBodyS,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _errorView(MobileScannerException error) {
    final denied = error.errorCode == MobileScannerErrorCode.permissionDenied;
    final message = denied
        ? '未获得相机权限，请在系统设置中允许后重试'
        : '相机启动失败：${error.errorDetails?.message ?? error.errorCode.name}';
    return Container(
      color: Tokens.bgCard,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.no_photography_outlined, size: 48, color: Tokens.textTertiary),
          const SizedBox(height: 16),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: Tokens.fontSizeBodyS,
              color: Tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: 160,
            height: 44,
            child: ElevatedButton(
              onPressed: _retryScan,
              style: ElevatedButton.styleFrom(
                backgroundColor: Tokens.brandPrimary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(Tokens.radiusButton),
                ),
              ),
              child: const Text('重新扫码'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _retryScan() async {
    setState(() => _errorMessage = '');
    try {
      await _controller.start();
    } catch (e) {
      Log.warn('ScanPage', '重启相机失败: $e');
    }
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handling) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw == null || raw.trim().isEmpty) continue;
      _handling = true;
      _handleRaw(raw.trim());
      return;
    }
  }

  void _handleRaw(String raw) {
    String endpoint = '';
    String nonce = '';
    String pcName = '';

    if (raw.startsWith('{')) {
      try {
        final json = jsonDecode(raw) as Map<String, dynamic>;
        if (json['v'] != 1 || json['nonce'] is! String || (json['nonce'] as String).isEmpty) {
          _fail('二维码已过期或不是 Aerie 配对码');
          return;
        }
        if (json['endpoint'] is! String) {
          _fail('二维码缺少 PC 端地址');
          return;
        }
        endpoint = json['endpoint'] as String;
        nonce = json['nonce'] as String;
        pcName = json['pcName'] as String? ?? '';
      } catch (_) {
        _fail('二维码内容不是有效的配对信息');
        return;
      }
    } else {
      // 纯 URL 兜底
      endpoint = raw;
    }

    final check = checkEndpoint(endpoint, allowInsecureWs: appState.allowInsecureWs);
    if (!check.ok) {
      _fail(check.message);
      return;
    }

    final param = PairingParam()
      ..endpoint = check.normalized
      ..nonce = nonce
      ..pcName = pcName;

    _controller.stop();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已识别配对二维码')),
    );
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => PairingPage(initial: param),
      ),
    );
  }

  /// 识别失败：提示后继续扫描。
  void _fail(String message) {
    if (!mounted) return;
    setState(() => _errorMessage = message);
    _handling = false;
  }
}
