<p align="center">
  <img src="docs/icon/icon-banner.png" width="820" alt="Peregrine 应用横幅">
</p>

# Peregrine

Peregrine 是一个独立开发的第三方移动客户端，用于通过局域网或自建的远程访问服务，连接你在电脑上运行的 DeepSeek Harness。项目由 HarmonyOS ArkTS 版本迁移为 Flutter 实现，当前主要面向 Android。

> 本应用与 DeepSeek（杭州深度求索人工智能基础技术研究有限公司）及其关联方不存在隶属、合作或授权关系，也不代表其官方立场。本应用不提供 AI 生成能力，也不参与内容的生成、审核或发布。

## 界面预览

> 以下截图均为应用真实运行界面（深色主题，Android）。点击图片可查看原图。

<table>
  <tr>
    <td align="center" width="33%">
      <img src="docs/TP/1.jpg" width="230" alt="Peregrine 首页空状态"><br>
      <sub><b>首页 · 空状态</b><br>未连接设备时展示鲸鱼娘插画、「探索未至之境」提示与「添加设备」入口</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/TP/2.jpg" width="230" alt="Peregrine 会话抽屉"><br>
      <sub><b>会话抽屉</b><br>顶部搜索对话名称，按工作区组织会话列表，底部显示设备连接状态</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/TP/3.jpg" width="230" alt="Peregrine 添加设备"><br>
      <sub><b>添加设备</b><br>支持扫描二维码与手动输入地址，并给出 PC 端插件安装指引</sub>
    </td>
  </tr>
</table>

## 功能特性

- **设备配对**：支持扫码、PIN 码与手动添加设备，配对信息本地持久化。
- **多设备管理**：设备列表管理、访问令牌安全存储、启动自动连接上次使用的设备。
- **会话聊天**：连接 PC 端后按会话收发消息，支持附件上传与暂存。
- **文件浏览**：按工作区查看文件树、搜索文件、下载文件并本地预览。
- **审批处理**：接收审批请求、查看详情，可结合生物识别完成高风险操作验证。
- **隐私优先**：数据仅在手机与已配对的 PC 之间直接传输，不经过第三方服务器中转，传输层使用 TLS 加密。
- **个性化设置**：深色/浅色主题、字号缩放等外观配置。

## 技术栈

| 类别 | 方案 |
| --- | --- |
| 框架 | Flutter / Dart 3 |
| 状态管理 | provider |
| 网络 | web_socket_channel（WebSocket + TLS） |
| 加密与标识 | cryptography（Ed25519）、crypto、uuid |
| 本地存储 | sqflite、shared_preferences |
| 安全存储 | flutter_secure_storage |
| 生物识别 | local_auth |
| 媒体与文件 | flutter_svg、mobile_scanner、image_picker、file_picker、open_filex |

## 环境要求

- Flutter SDK（Dart SDK `^3.14.0`）
- Android SDK（应用包名 `com.ppq.peregrineapp`）
- 已安装并运行 DeepSeek Harness 的 PC 端，且与手机处于同一局域网或可访问的自建远程服务

## 快速开始

```bash
# 拉取依赖
flutter pub get

# 运行（连接已调试设备）
flutter run

# 构建 Android 安装包
flutter build apk --release
```

> 注意：当前 `android/app/build.gradle.kts` 的 release 构建使用 debug 签名。如需分发给他人安装，请先配置自己的签名证书。

## 项目结构

```
lib/
├── main.dart                 # 应用入口、路由与主题
├── common/                   # 通用能力（主题令牌、日志、事件、工具）
├── model/                    # 数据模型（设备、配对、会话、传输）
├── network/                  # WebSocket 通道、协议常量与协议模型
├── providers/                # 全局状态（AppState）
├── services/                 # 配对、连接、文件、下载、审批、生物识别等业务服务
├── pages/                    # 页面（主页面、设备、配对、扫码、聊天、文件、审批、协议）
└── widgets/                  # 通用组件（SVG 图标等）
```

## 第三方素材与许可

1. 应用图标中的鲸鱼娘形象为社区二次创作作品，使用遵循 [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/deed.zh) 协议，不代表 DeepSeek 官方立场。
2. 原型角色「溟月」，作者：上善无形（B 站 @上善无形）。
3. DeepSeek 女仆鲸鱼娘二创作者：ZipZipPipe（B 站 @ZipZipPipe）。
4. 本应用使用的形象基于上述作品修改，同样遵循 CC BY-NC-SA 4.0 协议。

## 许可证

- 项目源代码采用 [Apache License 2.0](LICENSE) 授权。
- 图标、角色形象等美术素材不在该授权范围内，仍遵循 [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/deed.zh) 协议，署名信息见上方「第三方素材与许可」。因此包含该素材的整体应用不可用于商业用途。
- 本项目为独立开发的第三方客户端，与 DeepSeek 及其关联方不存在隶属、合作或授权关系，也不代表其官方立场。

## 反馈与支持

- 问题反馈、功能建议、版权与隐私相关诉求，请通过 [GitHub Issues](https://github.com/FrozenSquidward/peregrine_app_flutter/issues) 提交。
- 提交 Issue 时请尽量附上应用版本、设备型号、复现步骤与相关日志，便于定位问题。
- 请勿在公开 Issue 中提交密码、支付信息、身份证明或其他敏感内容。
