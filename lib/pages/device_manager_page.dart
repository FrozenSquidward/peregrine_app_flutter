// 对应 HarmonyOS: entry/src/main/ets/pages/DeviceManagerPage.ets
// 设置页：外观 / 字体 / 高级 / 设备管理 / 关于。

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../common/theme/tokens.dart';
import '../common/util/format.dart';
import '../main.dart' show connectionService;
import '../model/device.dart';
import '../network/connection_service.dart';
import '../network/protocol_constants.dart';
import '../providers/app_state.dart';
import '../services/device_store.dart';
import '../services/secure_store.dart';
import 'add_device_page.dart';
import 'agreement_page.dart';

class DeviceManagerPage extends StatefulWidget {
  const DeviceManagerPage({super.key});

  @override
  State<DeviceManagerPage> createState() => _DeviceManagerPageState();
}

class _DeviceManagerPageState extends State<DeviceManagerPage> {
  List<DeviceRecord> _devices = [];
  String _currentId = '';

  static const _fontOptions = <String, double>{
    '小': 0.9,
    '标准': 1,
    '大': 1.15,
    '特大': 1.3,
  };

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final list = await DeviceStore.list();
    final current = await DeviceStore.loadCurrentId();
    if (!mounted) return;
    setState(() {
      _devices = list;
      _currentId = current;
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    return Scaffold(
      backgroundColor: Tokens.bgBase,
      appBar: AppBar(title: const Text('设置')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: Tokens.pagePadding),
          children: [
            _groupTitle('外观'),
            _appearanceSection(app),
            _groupTitle('字体'),
            _fontSection(app),
            _groupTitle('高级'),
            _advancedSection(app),
            _groupTitle('设备'),
            _deviceSection(),
            _groupTitle('关于'),
            _aboutSection(),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _groupTitle(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 6),
      child: Text(
        text,
        style: TextStyle(fontSize: Tokens.fontSizeCaption, color: Tokens.textTertiary),
      ),
    );
  }

  Widget _card({required List<Widget> children, EdgeInsets? padding}) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) rows.add(Divider(height: 1, color: Tokens.lineDivider));
      rows.add(children[i]);
    }
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Tokens.bgCard,
        borderRadius: BorderRadius.circular(Tokens.radiusCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: rows,
      ),
    );
  }

  // ---------------- 外观 ----------------

  Widget _appearanceSection(AppState app) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Tokens.bgInput,
        borderRadius: BorderRadius.circular(Tokens.radiusTag),
      ),
      child: Row(
        children: [
          _modeChip('深色', !app.isLight, () => app.setColorMode('dark')),
          _modeChip('浅色', app.isLight, () => app.setColorMode('light')),
        ],
      ),
    );
  }

  Widget _modeChip(String label, bool selected, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? Tokens.brandPrimary : Colors.transparent,
            borderRadius: BorderRadius.circular(Tokens.radiusTag),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: Tokens.fontSizeBodyS,
              color: selected ? Colors.white : Tokens.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  // ---------------- 字体 ----------------

  Widget _fontSection(AppState app) {
    return _card(
      children: [
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: Tokens.bgInput,
            borderRadius: BorderRadius.circular(Tokens.radiusTag),
          ),
          child: Row(
            children: _fontOptions.entries
                .map(
                  (entry) => Expanded(
                    child: GestureDetector(
                      onTap: () => app.setFontScale(entry.value),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: (app.fontScale - entry.value).abs() < 0.01
                              ? Tokens.brandPrimary
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(Tokens.radiusTag),
                        ),
                        child: Text(
                          entry.key,
                          style: TextStyle(
                            fontSize: Tokens.fontSizeBodyS,
                            color: (app.fontScale - entry.value).abs() < 0.01
                                ? Colors.white
                                : Tokens.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          '会话消息与输入框字号会跟随调整',
          style: TextStyle(fontSize: Tokens.fontSizeCaption, color: Tokens.textTertiary),
        ),
      ],
    );
  }

  // ---------------- 高级 ----------------

  Widget _advancedSection(AppState app) {
    return _card(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '允许不加密连接',
                    style: TextStyle(fontSize: Tokens.fontSizeBodyS, color: Tokens.textPrimary),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '仅调试用：公网 ws:// 明文传输，存在被窃听风险',
                    style: TextStyle(fontSize: Tokens.fontSizeCaption, color: Tokens.textTertiary),
                  ),
                ],
              ),
            ),
            Switch(
              value: app.allowInsecureWs,
              activeThumbColor: Tokens.brandPrimary,
              onChanged: (v) => _onInsecureChanged(app, v),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _onInsecureChanged(AppState app, bool value) async {
    if (!value) {
      app.setAllowInsecureWs(false);
      return;
    }
    if (app.allowInsecureWs) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Tokens.bgElevated,
        title: Text('开启不加密连接？', style: TextStyle(color: Tokens.textPrimary)),
        content: Text(
          '开启后允许通过公网 ws:// 明文连接，会话内容与文件可能被同一网络中的他人窃听或篡改。仅在网络可信、临时调试时开启。',
          style: TextStyle(fontSize: Tokens.fontSizeBodyS, color: Tokens.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('取消', style: TextStyle(color: Tokens.textSecondary)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('仍然开启', style: TextStyle(color: Tokens.stateDanger)),
          ),
        ],
      ),
    );
    if (confirmed == true) app.setAllowInsecureWs(true);
  }

  // ---------------- 设备 ----------------

  Widget _deviceSection() {
    final children = <Widget>[];
    if (_devices.isEmpty) {
      children.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Text(
            '还没有已配对的设备',
            style: TextStyle(fontSize: Tokens.fontSizeBodyS, color: Tokens.textSecondary),
          ),
        ),
      );
    } else {
      for (final device in _devices) {
        children.add(_deviceRow(device));
      }
    }
    children.add(
      InkWell(
        onTap: () async {
          await Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const AddDevicePage()),
          );
          _reload();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '添加设备',
                  style: TextStyle(fontSize: Tokens.fontSizeBody, color: Tokens.brandPrimary),
                ),
              ),
              Icon(Icons.chevron_right, size: 16, color: Tokens.textTertiary),
            ],
          ),
        ),
      ),
    );
    return _card(children: children);
  }

  Widget _deviceRow(DeviceRecord device) {
    final bool isCurrent = device.deviceId == _currentId;
    final String name = _displayName(device);

    return InkWell(
      onTap: () => _activate(device),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              margin: const EdgeInsets.only(right: 10),
              decoration: BoxDecoration(
                color: _dotColor(device),
                shape: BoxShape.circle,
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: Tokens.fontSizeBody, color: Tokens.textPrimary),
                        ),
                      ),
                      if (isCurrent)
                        Container(
                          margin: const EdgeInsets.only(left: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Tokens.brandSoft,
                            borderRadius: BorderRadius.circular(Tokens.radiusTag),
                          ),
                          child: Text(
                            '当前',
                            style: TextStyle(fontSize: 11, color: Tokens.brandPrimary),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    device.endpoint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: Tokens.fontSizeCaption, color: Tokens.textTertiary),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '配对于 ${formatRelativeTime(device.pairedAt)}',
                    style: TextStyle(fontSize: Tokens.fontSizeCaption, color: Tokens.textTertiary),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () => _confirmRemove(device),
              child: Text(
                '解除',
                style: TextStyle(fontSize: Tokens.fontSizeBodyS, color: Tokens.stateDanger, fontWeight: FontWeight.w400),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------- 关于 ----------------

  Widget _aboutSection() {
    return _card(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '版本',
                  style: TextStyle(fontSize: Tokens.fontSizeBody, color: Tokens.textPrimary),
                ),
              ),
              Text(
                appVersion,
                style: TextStyle(fontSize: Tokens.fontSizeBodyS, color: Tokens.textSecondary),
              ),
            ],
          ),
        ),
        InkWell(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const AgreementPage()),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '服务协议',
                    style: TextStyle(fontSize: Tokens.fontSizeBody, color: Tokens.textPrimary),
                  ),
                ),
                Icon(Icons.chevron_right, size: 16, color: Tokens.textTertiary),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ---------------- 数据与动作 ----------------

  String _displayName(DeviceRecord device) {
    if (device.alias.isNotEmpty) return device.alias;
    if (device.pcName.isNotEmpty) return device.pcName;
    return device.deviceName;
  }

  Color _dotColor(DeviceRecord device) {
    if (device.deviceId != _currentId) return Tokens.textTertiary;
    final state = connectionService.getState();
    if (state == ConnStates.online) return Tokens.stateOnline;
    if (state == ConnStates.invalid) return Tokens.stateInvalid;
    return Tokens.stateOffline;
  }

  Future<void> _activate(DeviceRecord device) async {
    final bool isCurrent = device.deviceId == _currentId;
    if (isCurrent && connectionService.isOnline()) return;

    await DeviceStore.setCurrent(device.deviceId);
    await connectionService.connect(device);
    if (!mounted) return;
    setState(() => _currentId = device.deviceId);
    _toast('已切换到 ${_displayName(device)}');
  }

  void _confirmRemove(DeviceRecord device) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Tokens.bgCard,
        title: Text('解除配对', style: TextStyle(color: Tokens.textPrimary)),
        content: Text(
          '确定解除与「${_displayName(device)}」的配对吗？解除后需要在 PC 端重新配对。',
          style: TextStyle(fontSize: Tokens.fontSizeBodyS, color: Tokens.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('取消', style: TextStyle(color: Tokens.textSecondary)),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              _remove(device);
            },
            child: Text('解除', style: TextStyle(color: Tokens.stateDanger)),
          ),
        ],
      ),
    );
  }

  Future<void> _remove(DeviceRecord device) async {
    final bool isCurrent = device.deviceId == _currentId;
    if (isCurrent && connectionService.isOnline()) {
      try {
        await connectionService.request(
          Methods.pairRevoke,
          {'deviceId': device.deviceId},
          10000,
        );
      } catch (_) {
        // 远端吊销失败不阻塞本地移除
      }
    }
    if (isCurrent) {
      connectionService.disconnect();
    }
    await SecureStore.remove(tokenAlias(device.deviceId));
    await DeviceStore.markRevoked(device.deviceId);
    await DeviceStore.remove(device.deviceId);
    await _reload();

    // 若还有设备，自动连接当前或第一个
    final remaining = await DeviceStore.list();
    if (remaining.isNotEmpty) {
      final next = await DeviceStore.loadCurrentId();
      final target = remaining.where((d) => d.deviceId == next).firstOrNull ?? remaining.first;
      await connectionService.connect(target);
      if (mounted) await _reload();
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }
}
