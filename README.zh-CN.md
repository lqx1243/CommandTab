<img src="docs/app-icon.png" width="88" height="88" alt="两扇重叠的窗口">

# CommandTab

[English](README.md)

CommandTab 是一款轻量的 macOS 菜单栏工具，用 **⌘ Tab** 在各个窗口之间切换。同一应用打开的多个窗口各占一张卡片。

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/switcher-zh-CN-dark.png">
  <img src="docs/switcher-zh-CN-light.png" width="764" alt="CommandTab 显示访达的「文稿」和「下载」两个窗口，以及文本编辑的「会议记录.txt」。当前选中「下载」。">
</picture>

按住 ⌘，点按 Tab 选择窗口。图中选中了「下载」，松开 ⌘ 就会切换到这个访达窗口。

软件没有设置面板，正常使用时菜单里只有「退出 CommandTab」。可以用终端[控制菜单栏图标和动效](#菜单栏图标)、[查询运行状态](#查询状态)，也可以[修改源码调整切换节奏与布局](#切换节奏与布局)。

CommandTab 使用 Swift 和 AppKit 编写，开发过程中有 AI 辅助。

## 编译前请先审核源码

在仓库首页选择 **Code → Download ZIP** 下载并解压源码，也可以用 Git 克隆仓库。

> [!IMPORTANT]
> **运行任何构建或测试命令前，请先自行审核这次下载的源码。** 构建脚本可以在你的 Mac 上执行命令。获得辅助功能授权后，CommandTab 可以过滤全局按键事件，并将其他应用的窗口置前。

- 检查 [Makefile](Makefile)、[打包脚本](Tools/PackageApp.swift)、[可选的登录引导](Tools/LoginGuide.swift) 和 [Package.swift](Package.swift)，确认有没有意料之外的命令、下载或依赖。
- 检查[应用源码](Sources/CommandTab)，尤其是[按键过滤](Sources/CommandTab/HotKeys.swift)和[窗口处理](Sources/CommandTab/DesktopWindow.swift)。留意记录按键、保存窗口标题、向外发送数据等恶意或异常行为。
- 如果打算运行测试，也请先审核[应用测试](Tests/CommandTabTests)和[打包工具测试](Tools/PackageAppTests.swift)。

**自行检查并确认可信后，再在本机编译你审核过的那份源码。** 如有疑虑，请先停止，不要编译、运行或授予权限。

## 从源码安装

发布包只提供源码。构建使用 Mac 自带的系统框架和 Swift 工具链，无第三方依赖，无需付费 Apple 开发者会员。

运行目标为 macOS 14 或更高版本。构建需要 **Swift 6** 工具链，可使用配套的 [Command Line Tools for Xcode](https://developer.apple.com/documentation/xcode/installing-the-command-line-tools/) 或完整 Xcode。系统能否安装相应的工具链取决于 macOS 具体版本。当前已在 Apple 芯片 Mac 上验证。

1. 如果尚未安装开发工具，在「终端」运行 `xcode-select --install`，等安装完成。运行 `swift --version` 确认版本。
2. 在终端输入 `cd `（留一个空格），将解压后的文件夹拖进终端并回车。确认当前目录下有 `Makefile`，然后运行下面的命令。

   ```sh
   make app && open -R build/CommandTab.app
   ```

3. 访达会选中生成的应用。把它拖到「应用程序」或个人的 `~/Applications` 文件夹，**从最终位置首次打开**。
4. 在「系统设置 → 隐私与安全性 → 辅助功能」允许 CommandTab。找不到时，点 **＋** 添加实际安装的应用。请避免让多个工具同时接管 ⌘ Tab。

`make app` 会在本机编译当前架构的程序，打包图标和中英文资源，再签名并校验。默认使用临时签名，也可[指定签名身份](#更新后保留辅助功能授权)。构建不会启动程序或重置权限。

### 登录时打开

习惯手动启动的话，可以跳过这一节。想看引导时，先把应用放到最终位置，再在审核过的源码目录运行以下命令。

```sh
make login-guide
```

命令会打开系统设置的「登录项」页面，并用临时浮窗显示所选应用的版本和路径。空间足够时，箭头会指向设置窗口。点「在访达中显示」可以选中这份应用。点「关闭」即可回到终端。引导只在运行命令时出现，不检查或更改你的登录项。

如果找到多份应用，可以先用 `make locations` 核对，再用 `make login-guide APP="/Applications/CommandTab.app"` 指定要添加的那一份。

要在登录 Mac 后自动启动 CommandTab，进入「系统设置 → 通用 → 登录项与扩展 → 登录时打开」，点 **＋**，选中实际使用的 `CommandTab.app`。macOS 14 中这一页叫「登录项」。要取消自动启动，选中它再点 **−**。

CommandTab 不会自行添加登录项。[macOS 的这个选项](https://support.apple.com/zh-cn/guide/mac-help/mh15189/mac)会在你登录后打开主程序，无需额外的后台服务。移动应用后，请检查登录项是否仍指向正确的副本。

## 使用

| 操作 | 结果 |
| --- | --- |
| 轻按 ⌘ Tab | 在最近用过的两扇窗口间往返 |
| 按住 ⌘，点按 Tab | 按最近使用顺序逐个选择。松开 ⌘ 确认 |
| 按住 ⌘ 和 Tab | 自动轮换并逐渐加速。松开 Tab 暂停 |
| 点击窗口卡片 | 立即切换。单纯悬停不会改变键盘选择 |
| 点菜单栏双窗图标并退出 | 恢复 macOS 的应用切换器 |

菜单和提示跟随系统的中英文语言偏好。应用名称和窗口标题保留原文。

面板遵循系统的「减弱动态效果」设置，只列出各显示器当前桌面的窗口，跳过已最小化、隐藏的窗口。若没有候选窗口，会给出简短提示。

## 自定义

### 菜单栏图标

图标和动效默认都开启。从 0.5.3 起，在「终端」运行对应的命令就能单独设置。CommandTab 大约每两秒检查一次，重新打开后也会保留你的选择。无需重启或重新编译。

| 操作 | 终端命令 |
| --- | --- |
| 隐藏图标 | `defaults write local.commandtab.CommandTab ShowMenuBarIcon -bool false` |
| 显示图标 | `defaults write local.commandtab.CommandTab ShowMenuBarIcon -bool true` |
| 关闭图标动效 | `defaults write local.commandtab.CommandTab AnimateMenuBarIcon -bool false` |
| 开启图标动效 | `defaults write local.commandtab.CommandTab AnimateMenuBarIcon -bool true` |
| 清除图标显示偏好 | `defaults delete local.commandtab.CommandTab ShowMenuBarIcon` |
| 清除图标动效偏好 | `defaults delete local.commandtab.CommandTab AnimateMenuBarIcon` |

清除某项偏好会恢复该项默认值。隐藏图标后，⌘ Tab 仍可正常切换。缺少辅助功能授权或快捷键失效时，菜单栏仍会显示警告三角形。

图标隐藏时，在访达里再次打开正在运行的 CommandTab，图标会重新出现，直到下一次按 ⌘ Tab。点图标即可选择「退出 CommandTab」。也可以在[活动监视器](https://support.apple.com/zh-hans/guide/activity-monitor/actmntr1002/10.14/mac/26)里选中 CommandTab，点「停止」再选「退出」。在终端运行 `pkill -TERM -x -u "$(id -u)" CommandTab` 会结束你当前账户下所有名称恰好为 `CommandTab` 的进程。

窗口列表出现时，图标里的两扇窗口会左右交换位置，停住后不再循环。松开 ⌘ 或点击窗口时复位。快按、空桌面、隐藏图标或开启「减弱动态效果」时，图标不会动。动效开关只影响菜单栏图标，切换面板的淡入淡出保持原样。

### 查询状态

脚本或 agent 可以直接运行应用包里的可执行文件。编译 **0.5.3 或更新版本**后，在项目目录运行以下命令。如果已经移动应用，请把 `./build/CommandTab.app` 换成实际安装路径。

```sh
./build/CommandTab.app/Contents/MacOS/CommandTab --status
```

命令输出一行 JSON 后立即退出，不启动切换器，也不请求辅助功能授权。

```json
{"animateMenuBarIcon":true,"running":true,"showMenuBarIcon":true}
```

`running` 表示是否已有 CommandTab 实例在运行。若沙盒无法访问图形会话且未找到实例，返回 `null`，脚本应将其视为未知。这个字段不能判断快捷键是否可用，也不区分同一标识下的不同副本。用 `make locations` 核对运行路径和版本。

另两项返回图标和动效的偏好值，未设置时返回默认值。临时退出菜单、警告图标或「减弱动态效果」都可能影响实际显示。

### 切换节奏与布局

如果快速切换时面板偶尔闪一下，可以试着把 [CommandTab.swift](Sources/CommandTab/CommandTab.swift) 里的 `.milliseconds(110)` 改成 `.milliseconds(180)`。面板会晚 70 毫秒出现，松开 ⌘ 仍然立即确认切换。

| 想调整什么 | 去哪里改 |
| --- | --- |
| 按住 Tab 多久开始轮换、轮换如何加速 | [HotKeys.swift](Sources/CommandTab/HotKeys.swift) 的 `Session.press` 和 `Session.tick` |
| 卡片大小、每行最多显示几项 | [PanelLayout.swift](Sources/CommandTab/PanelLayout.swift) 的 `cardSize` 和 `maxColumns` |
| 淡入和淡出时长 | [SwitcherPanel.swift](Sources/CommandTab/SwitcherPanel.swift) 的 `Fade.Direction.duration` |

部分[测试](Tests/CommandTabTests)会核对默认参数。以上面的显示延迟为例，改动后也要更新 [WindowStoreTests.swift](Tests/CommandTabTests/WindowStoreTests.swift) 里的预期延迟。检查改动后运行 `make test`，再[重新编译并安装](#从源码安装)。

## 权限和隐私

CommandTab 只主动请求辅助功能授权。你可以随时在系统设置中撤销授权。

- 全局事件过滤器读取按下和松开事件的键码以识别 Tab，并检查修饰键和 Tab 的重复状态。其他键直接放行。程序不提取输入字符，不保存按键记录。
- 窗口识别使用辅助功能接口和系统窗口元数据。为了识别[助手进程](Sources/CommandTab/WindowSource.swift)持有的窗口，程序还会核对父进程 ID 和应用包路径。界面显示窗口标题和应用图标。最近使用历史只在内存中保留，最多 512 个窗口标识。
- 不截屏，不请求录屏或输入监控权限，不联网，不收集遥测，不添加登录项。

## 更新与移除

下载并[审核新版源码](#编译前请先审核源码)。先在新版源码目录查看各副本的路径、版本和运行状态，再退出要更新的那一份。

```sh
make locations
```

`make update` 会检查 `~/Applications` 和 `/Applications` 第一层的应用，也会识别从其他位置启动的副本。有多个候选时会列出路径并停止。项目里的 `build/CommandTab.app` 若未运行，只有在没有其他候选时才作为更新目标。

有多个版本、安装在子目录或使用自定义位置时，请指定完整路径。例如，要单独更新个人「应用程序」里的副本，可以运行以下命令。

```sh
make update APP="$HOME/Applications/CommandTab.app"
```

系统「应用程序」目录可用 `make update APP="/Applications/CommandTab.app"`。指定的应用必须存在，路径错误时不会改用其他副本。目标目录需要可写。成功后，从同一位置重新打开应用。

`make update` 会在本机编译，先在临时目录签名并校验，再把旧版备份到 `.build/`，最后在原路径整体替换。内容完全一致时跳过替换。程序仍在运行、目标版本更高或同版本构建号更高时，拒绝覆盖。命令不会下载代码、退出应用或清除权限。

### 更新后保留辅助功能授权

**先试 ⌘ Tab，切换正常就无需改权限。** 若菜单栏提示缺少授权，到「隐私与安全性 → 辅助功能」核对当前安装的副本，必要时重新允许。

[临时签名与具体构建绑定](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements)，换版后 macOS 可能把它当作新应用。如果已有 Apple Development 签名身份，运行 `security find-identity -v -p codesigning` 查看可用身份。首次构建和后续更新都可以通过 `SIGN_IDENTITY` 指定同一证书。下例中的占位符请换成实际的证书指纹。

```sh
make update APP="$HOME/Applications/CommandTab.app" SIGN_IDENTITY="YOUR_CERTIFICATE_FINGERPRINT"
```

保持签名身份一致有助于系统识别更新。首次更换签名身份时仍可能需要重新授权。若指定的身份不可用，或即将用临时签名覆盖有证书签名的应用，构建会停止。

### 移除 CommandTab

退出应用，移除自行添加的[登录项](#登录时打开)，在辅助功能列表关闭 CommandTab，再将应用移到废纸篓。

## 兼容性与测试

特殊窗口可能缺失或无法置前。已有「系统设置」和「密码」可见却无法切入的反馈。Steam 主窗口已能列出，助手进程持有多个窗口时的焦点顺序仍需核实。全屏、跨桌面和外接显示器的表现也可能因应用而异。

开发者可在已登录图形桌面的 Mac 上运行 `make test`。测试使用本进程的不可见窗口和模拟按键，读取窗口层级与边界，不向其他应用发送按键。`make test-package` 会用临时副本检查路径选择与版本比较，也会验证提示卡的摆放位置。安装无需运行测试。

## 许可证

Copyright © 2026 CommandTab contributors

CommandTab 采用 [GNU 通用公共许可证第 3 版](LICENSE)（`GPL-3.0-only`）。你可以按该许可证使用、修改和再分发本软件。分发修改版时须保留相关声明，标明修改及日期，并遵守同一许可的相应源码提供要求。软件按现状提供，不作担保。完整条款见 [LICENSE](LICENSE)。
