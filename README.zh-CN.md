<img src="docs/app-icon.png" width="88" height="88" alt="两扇重叠的窗口">

# CommandTab

[English](README.md) · [终端命令](docs/usage.zh-CN.md) · [更新与移除](docs/updating.zh-CN.md)

在 macOS 上用 **⌘ Tab** 切换到具体窗口。比如同时打开访达的「文稿」和「下载」，就能在这两扇窗口之间直接切换。

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/switcher-zh-CN-dark.png">
  <img src="docs/switcher-zh-CN-light.png" width="764" alt="CommandTab 显示访达的「文稿」和「下载」两个窗口，以及文本编辑的「会议记录.txt」。当前选中「下载」。">
</picture>

CommandTab 是一款轻量的菜单栏工具，使用 Swift 和 AppKit 编写，开发过程中有 AI 辅助。没有第三方依赖，也没有设置面板，菜单里只有「退出 CommandTab」。

## 使用

| 操作 | 效果 |
| --- | --- |
| 轻按 ⌘ Tab | 在最近用过的两扇窗口间往返 |
| 按住 ⌘，点按 Tab | 逐个选择窗口，松开 ⌘ 确认 |
| 按住 ⌘ 和 Tab | 自动轮换并逐渐加速，松开 Tab 暂停 |
| 点击卡片 | 立即切换，悬停不改变键盘选择 |
| 退出 CommandTab | 恢复 macOS 的应用切换器 |

切换时跳过隐藏和最小化的窗口。进入调度中心或「显示桌面」时暂停切换。菜单和提示跟随系统的中英文语言偏好。

## 从源码安装

仓库只分发源码。需要 macOS 14 或更高版本，以及 [Command Line Tools for Xcode](https://developer.apple.com/documentation/xcode/installing-the-command-line-tools/) 或 Xcode 提供的 Swift 6。无需付费开发者账户。已在 Apple 芯片的 Mac 上测试。

> [!IMPORTANT]
> **编译或运行测试前，请先审核下载的源码。** 检查[构建脚本和应用代码](docs/development.zh-CN.md#审核源码)中是否包含可疑命令，是否会记录按键或向外发送数据。只编译、运行自己信任的副本。

CommandTab 需要**辅助功能**授权来过滤全局按键事件、识别 ⌘ Tab、读取窗口信息并将选中的窗口置前。程序不记录按键、不截屏、不联网，也不申请录屏或输入监控权限。[了解窗口数据的处理方式](docs/development.zh-CN.md#权限和隐私)

1. 从 **Code → Download ZIP** 下载并解压，或克隆仓库。缺少开发工具时，在终端运行 `xcode-select --install`，安装后用 `swift --version` 确认版本。
2. 审核源码后，在终端输入 `cd` 和一个空格，把包含 `Makefile` 的文件夹拖入终端并回车。首次安装时运行以下命令。

   ```sh
   make app && open -R build/CommandTab.app
   ```

3. 把访达中选中的应用移到「应用程序」或其他长期保留的目录，再从那里打开。移出源码目录后即可删除源码。
4. 在「系统设置 → 隐私与安全性 → 辅助功能」中打开 CommandTab。列表中找不到时，点「＋」选择安装好的应用。授权生效后引导卡自动收起。[排查授权问题](docs/updating.zh-CN.md#更新后重新允许辅助功能仍无效)

已有旧版时，请用 `make update` [原地更新](docs/updating.zh-CN.md)。签名变化可能需要重新授权，影响当前账户下所有同标识副本。

## 更多说明

- [显示或隐藏菜单栏图标、调整动效](docs/usage.zh-CN.md#菜单栏图标)，[设置登录时打开](docs/usage.zh-CN.md#登录时打开)，查询[版本](docs/usage.zh-CN.md#查询版本)和 [JSON 状态](docs/usage.zh-CN.md#查询状态)。
- [更新或移除应用](docs/updating.zh-CN.md)，了解自定义安装路径、备份、签名和授权恢复。
- [修改源码调整切换节奏与布局](docs/development.zh-CN.md#切换节奏与布局)，或[运行测试](docs/development.zh-CN.md#测试)。

## 许可证

Copyright © 2026 CommandTab contributors

[GNU 通用公共许可证第 3 版](LICENSE)（`GPL-3.0-only`）。
