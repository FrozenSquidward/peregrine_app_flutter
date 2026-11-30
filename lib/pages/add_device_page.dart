// 对应 HarmonyOS: entry/src/main/ets/pages/AddDevicePage.ets
// 添加设备入口页面：扫码 / 手动输入。

import 'package:flutter/material.dart';

import '../common/theme/tokens.dart';
import 'pairing_page.dart';
import 'scan_page.dart';

/// 添加设备：扫码与手动输入两种接入方式的统一入口。
class AddDevicePage extends StatelessWidget {
  const AddDevicePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Tokens.bgBase,
      appBar: AppBar(title: const Text('添加设备')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Tokens.pagePadding,
            Tokens.pagePadding,
            Tokens.pagePadding,
            24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _entryCard(
                icon: Icons.qr_code_2,
                title: '扫描二维码',
                description: '扫描 PC 端「移动访问」面板中的配对二维码',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ScanPage()),
                ),
              ),
              _entryCard(
                icon: Icons.edit,
                title: '手动输入地址',
                description: '输入 ip:port 或 FRP 的 wss:// 地址',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const PairingPage()),
                ),
              ),
              const Spacer(),
              _tipBox(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _entryCard({
    required IconData icon,
    required String title,
    required String description,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: Tokens.bgCard,
        borderRadius: BorderRadius.circular(Tokens.radiusCard),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(Tokens.radiusCard),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(Tokens.rowPadding),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Tokens.bgInput,
                    borderRadius: BorderRadius.circular(Tokens.radiusButton),
                  ),
                  child: Icon(icon, color: Tokens.brandPrimary, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: Tokens.fontSizeBody,
                          color: Tokens.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        description,
                        style: TextStyle(
                          fontSize: Tokens.fontSizeCaption,
                          color: Tokens.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right,
                  size: 20,
                  color: Tokens.textTertiary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tipBox() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RichText(
            text: TextSpan(
              style: TextStyle(
                fontSize: Tokens.fontSizeCaption,
                color: Tokens.textTertiary,
              ),
              children: [
                const TextSpan(
                  text: '首次连接前，请先在 PC 端 DeepSeek Harness 的「添加插件」中搜索 ',
                ),
                TextSpan(
                  text: 'dsh-plugin-aerie',
                  style: TextStyle(color: Tokens.brandPrimary),
                ),
                const TextSpan(
                  text: ' 并安装；重载后左侧导航会出现「移动访问」，打开面板即可生成配对二维码或 PIN。',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
