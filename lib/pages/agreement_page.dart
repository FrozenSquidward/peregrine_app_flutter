/**
 * 服务协议 / 隐私政策页。
 * 对应 HarmonyOS: entry/src/main/ets/pages/AgreementPage.ets
 */

import 'package:flutter/material.dart';

import 'package:peregrine_app_flutter/common/theme/tokens.dart';
import 'package:peregrine_app_flutter/widgets/svg_icon.dart';

class AgreementPage extends StatefulWidget {
  const AgreementPage({super.key});

  @override
  State<AgreementPage> createState() => _AgreementPageState();
}

class _AgreementPageState extends State<AgreementPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Tokens.bgBase,
      body: Column(
        children: [
          _buildHeader(),
          TabBar(
            controller: _tabController,
            labelColor: Tokens.brandPrimary,
            unselectedLabelColor: Tokens.textSecondary,
            indicatorColor: Tokens.brandPrimary,
            labelStyle: const TextStyle(
              fontSize: Tokens.fontSizeBodyS,
              fontWeight: FontWeight.w500,
            ),
            unselectedLabelStyle: const TextStyle(
              fontSize: Tokens.fontSizeBodyS,
            ),
            tabs: const [
              Tab(text: '用户协议'),
              Tab(text: '隐私政策'),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: const [
                _UserAgreementView(),
                _PrivacyPolicyView(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: EdgeInsets.only(
        top: MediaQuery.paddingOf(context).top + 4,
        left: 8,
        right: 12,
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
                '服务协议',
                style: TextStyle(
                  fontSize: Tokens.fontSizeH2,
                  fontWeight: FontWeight.w500,
                  color: Tokens.textPrimary,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(width: 44),
          ],
        ),
      ),
    );
  }
}

// ---------------- 用户协议 ----------------

class _UserAgreementView extends StatelessWidget {
  const _UserAgreementView();

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(
        horizontal: Tokens.pagePadding,
        vertical: 8,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '生效日期：2026 年 11 月 27 日',
            style: TextStyle(
              fontSize: Tokens.fontSizeCaption,
              color: Tokens.textTertiary,
            ),
          ),
          _sectionTitle('一、应用性质'),
          _paragraph(
            'Peregrine 是独立开发的第三方移动客户端，用于通过局域网或自建的远程访问服务连接你在电脑上运行的 DeepSeek Harness。',
          ),
          _paragraph(
            '本应用与 DeepSeek（杭州深度求索人工智能基础技术研究有限公司）及其关联方不存在隶属、合作或授权关系，也不代表其官方立场。',
          ),
          _paragraph(
            '本应用不提供 AI 生成能力，也不参与内容的生成、审核或发布。',
          ),
          _sectionTitle('二、第三方素材与许可'),
          _paragraph(
            '1. 本应用图标中的鲸鱼娘形象为社区二次创作作品，使用遵循 CC BY-NC-SA 4.0 协议，不代表 DeepSeek 官方立场。',
          ),
          _paragraph(
            '2. 原型角色「溟月」，作者：上善无形（B 站 @上善无形）。',
          ),
          _paragraph(
            '3. DeepSeek 女仆鲸鱼娘二创作者：ZipZipPipe（B 站 @ZipZipPipe）。',
          ),
          _paragraph(
            '4. 本应用使用的形象基于上述作品修改，同样遵循 CC BY-NC-SA 4.0 协议。',
          ),
          _paragraph(
            '5. 协议原文：https://creativecommons.org/licenses/by-nc-sa/4.0/deed.zh',
          ),
          _sectionTitle('三、版权通知'),
          _paragraph(
            '如果你认为与本应用相关的内容侵犯了你的版权，请向我们发送具体、善意的举报。通知请通过项目仓库的 GitHub Issues 提交：',
          ),
          _contactLine('https://github.com/FrozenSquidward/peregrine_app_flutter/issues'),
          _paragraph('通知中请包含以下信息：'),
          _paragraph('1. 你的全名及可靠的联系方式；'),
          _paragraph(
            '2. 受版权保护作品的说明；如有，请附原作品链接或其他证明；',
          ),
          _paragraph(
            '3. 你认为侵权的具体页面、图片、账户或材料，以及足以让我们定位该内容的信息；',
          ),
          _paragraph(
            '4. 声明你有善意理由相信该争议使用未经版权所有者、其代理人或法律授权；',
          ),
          _paragraph(
            '5. 声明通知内容准确，并且你是版权所有者或获授权代表版权所有者行事；',
          ),
          _paragraph('6. 你的实体签名或电子签名。'),
          _sectionTitle('四、处理与反通知'),
          _paragraph(
            '1. 我们可能要求补充缺失信息，将通知分享给提供争议材料的人，或限制内容访问；如果举报未指出可处理的问题，也可能不采取行动。',
          ),
          _paragraph(
            '2. 对重复或严重侵权行为，我们会在适当情况下另行处理。',
          ),
          _paragraph(
            '3. 如果你的材料因版权举报而受到限制，并且你认为这是错误或误认，可在 https://github.com/FrozenSquidward/peregrine_app_flutter/issues 提交反通知，说明受影响的材料、应当恢复的理由、你的联系方式，以及适用法律要求的任何声明。我们可能会将反通知转交给原举报人。',
          ),
          _sectionTitle('五、敏感材料'),
          _paragraph(
            '请勿通过公开渠道发送密码、支付信息、政府签发的身份证明或与主张无关的私人文件。除非我们明确要求以安全方式提供，否则请勿再次发送非法或高度敏感的内容。',
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: Tokens.fontSizeH2,
          fontWeight: FontWeight.w500,
          color: Tokens.textPrimary,
        ),
      ),
    );
  }

  Widget _paragraph(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: Tokens.fontSizeBodyS,
          color: Tokens.textSecondary,
          height: 22 / Tokens.fontSizeBodyS,
        ),
      ),
    );
  }

  Widget _contactLine(String contact) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        contact,
        style: TextStyle(
          fontSize: Tokens.fontSizeBodyS,
          color: Tokens.brandPrimary,
        ),
      ),
    );
  }
}

// ---------------- 隐私政策 ----------------

class _PrivacyPolicyView extends StatelessWidget {
  const _PrivacyPolicyView();

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(
        horizontal: Tokens.pagePadding,
        vertical: 8,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '生效日期：2026 年 11 月 27 日',
            style: TextStyle(
              fontSize: Tokens.fontSizeCaption,
              color: Tokens.textTertiary,
            ),
          ),
          _sectionTitle('一、我们收集的信息'),
          _paragraph(
            '本应用本身不直接收集或上传任何个人信息。所有数据传输均建立在你自主配对的 PC 端与移动设备之间的直接连接之上。',
          ),
          _paragraph(
            '我们仅在本地存储以下信息：已配对设备列表、设备访问令牌（存储于系统安全存储区）、下载文件索引、审批历史记录。',
          ),
          _sectionTitle('二、数据存储与传输'),
          _paragraph(
            '所有数据仅在你的设备与配对的 PC 之间传输，不经过任何第三方服务器中转。传输层使用 TLS 加密。',
          ),
          _paragraph(
            '本地存储数据不会上传至任何云端。卸载应用将清除所有本地数据。',
          ),
          _sectionTitle('三、权限使用说明'),
          _paragraph(
            '网络权限：用于建立与 PC 端的 WebSocket 连接（局域网或自建远程访问服务），收发消息、文件与审批数据。',
          ),
          _paragraph(
            '生物识别：仅在你开启「生物识别」开关后，用于高风险审批的身份验证；生物特征由系统安全模块处理，应用不会读取或存储。',
          ),
          _paragraph(
            '相机权限：仅在你主动使用「扫码配对」时启用，用于识别 PC 端展示的配对二维码；不会录像、拍照或上传画面。',
          ),
          _paragraph(
            '相册与文件权限：仅在你主动选择图片、视频或文件作为聊天附件时，读取你所选的内容；不会扫描、读取或上传其他文件。',
          ),
          _paragraph(
            '存储权限：用于在应用私有目录保存下载文件、审批历史与设备配对信息，卸载应用后即清除。',
          ),
          _sectionTitle('四、第三方 SDK'),
          _paragraph(
            '本应用使用以下第三方 SDK，其隐私政策请参阅各自文档：',
          ),
          _paragraph('• flutter_secure_storage — Android EncryptedSharedPreferences / iOS Keychain'),
          _paragraph('• sqflite — 本地 SQLite 数据库'),
          _paragraph('• shared_preferences — 本地键值存储'),
          _paragraph('• flutter_svg — SVG 图标渲染'),
          _sectionTitle('五、联系我们'),
          _paragraph(
            '如对本隐私政策有任何疑问或诉求，请在 https://github.com/FrozenSquidward/peregrine_app_flutter/issues 提交 Issue。',
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: Tokens.fontSizeH2,
          fontWeight: FontWeight.w500,
          color: Tokens.textPrimary,
        ),
      ),
    );
  }

  Widget _paragraph(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: Tokens.fontSizeBodyS,
          color: Tokens.textSecondary,
          height: 22 / Tokens.fontSizeBodyS,
        ),
      ),
    );
  }
}
