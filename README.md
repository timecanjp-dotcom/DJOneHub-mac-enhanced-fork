# DJOneHub mac-enhanced 非官方修改版

DJOneHub 是大疆第一代 4G 模块的 macOS 客户端，可通过 USB 上网、收发短信与处理通话。

本仓库基于 [rogerbush007-a11y/DJOneHub-mac-enhanced v1.2.10](https://github.com/rogerbush007-a11y/DJOneHub-mac-enhanced/releases/tag/v1.2.10)，原项目包含 [iniwex5/VoHive](https://github.com/iniwex5/vohive) 的代码。这里发布的是非官方、非商业修改版。原项目的使用说明见 [UPSTREAM-README.md](UPSTREAM-README.md)。

## 界面截图

截图由实际 SwiftUI 界面生成，使用示例数据。

| 拨号 | 4G 与连接模式 | APN 设置 |
| --- | --- | --- |
| <img src="docs/screenshots/dialpad.png" alt="DJOneHub 拨号界面" width="235"> | <img src="docs/screenshots/network-modes.png" alt="4G 开关与连接模式" width="260"> | <img src="docs/screenshots/apn-settings.png" alt="读取和编辑 APN 的表单" width="290"> |

## 修改内容

- **菜单栏入口** 左键点击右上角的电话图标直接打开主窗口，右键仅显示「退出 DJOneHub」。点红色关闭按钮或按 `⌘W` 会收起主窗口，Dock 图标随之隐藏，后台继续运行。

- **4G 开关** 修复关闭后无法可靠开启、状态读取失败的问题。重新开启时，后台尝试获取地址，设置界面可以继续操作。
- **iPad 往返 Mac** 切到 iPad 模式时在模块上保存标记。插回运行此版本的 Mac 后，客户端会尝试恢复 USB 音频，设置页自动刷新。锁屏联网保活取决于模块是否允许安装相应服务。
- **APN 设置** 「设置」中的原生表单可读取和保存主数据 APN、用户名、密码、验证类型和 IPv4／IPv6 协议。「AT 调试」仍可用。

## 安装

从 [Releases](https://github.com/timecanjp-dotcom/DJOneHub-mac-enhanced-fork/releases) 下载 DMG，打开其中的「安装 DJOneHub.command」。安装包包含 Apple 芯片与 Intel 架构，要求 macOS 13 或更新版本。这是临时签名的测试版，尚未进行 Intel 真机测试。

本机已验证 4G 开关往返、插回 Mac 后恢复 USB 音频、界面刷新，以及 APN 读取。更换运营商配置后的实际拨号联网、另一台 Mac 上的完整往返还需在对应设备上验证。

## 许可证与源码

项目使用 [PolyForm Noncommercial License 1.0.0](LICENSE)。第三方组件见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。发布的 DMG 及 Release 附件包含 libusb 1.0.30 对应源码与 LGPL 许可文本。构建该库的方式见 [macOS 通用打包脚本](scripts/package-macos-universal.sh)。

Required Notice: Copyright iniwex5 (https://github.com/iniwex5/vohive)
