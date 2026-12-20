<img src="docs/app-icon.png" width="88" height="88" alt="两扇重叠的窗口">

# CommandTab

[English](README.md)

CommandTab 是一款轻量的 macOS 菜单栏工具，用 **⌘ Tab** 在各个窗口之间切换。同一应用打开的多个窗口各占一张卡片。

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/switcher-zh-CN-dark.png">
  <img src="docs/switcher-zh-CN-light.png" width="764" alt="CommandTab 显示访达的「文稿」和「下载」两个窗口，以及文本编辑的「会议记录.txt」。当前选中「下载」。">
</picture>

按住 ⌘，点按 Tab 选择窗口。图中选中了「下载」，松开 ⌘ 就会切换到这个访达窗口。

菜单里只有「退出 CommandTab」。可以用终端[打开可选的登录引导](#登录时打开)、[控制菜单栏图标和动效](#菜单栏图标)、[查询版本](#查询版本)或[查询运行状态](#查询状态)，也可以[修改源码调整切换节奏与布局](#切换节奏与布局)。

CommandTab 使用 Swift 和 AppKit 编写，开发过程中有 AI 辅助。

## 编译前请先审核源码

在仓库首页选择 **Code → Download ZIP** 下载并解压源码，也可以用 Git 克隆仓库。

> [!IMPORTANT]
> **运行任何构建或测试命令前，请先自行审核这次下载的源码。** 构建脚本可以在你的 Mac 上执行命令。获得辅助功能授权后，CommandTab 可以过滤全局按键事件，并将其他应用的窗口置前。

- 检查 [Makefile](Makefile)、[打包脚本](Tools/PackageApp.swift) 和 [Package.swift](Package.swift)，确认有没有意料之外的命令、下载或依赖。
- 检查[应用源码](Sources/CommandTab)，尤其是[按键过滤](Sources/CommandTab/HotKeys.swift)、[窗口处理](Sources/CommandTab/DesktopWindow.swift)和[辅助功能与登录引导](Sources/CommandTab/SettingsGuide.swift)。留意记录按键、保存窗口标题、向外发送数据等恶意或异常行为。
- 如果打算运行测试，也请先审核[应用测试](Tests/CommandTabTests)、[打包工具测试](Tools/PackageAppTests.swift)和[报告校验工具](Tools/CheckTestReports.swift)。

**自行检查并确认可信后，再在本机编译你审核过的那份源码。** 如有疑虑，请先停止，不要编译、运行或授予权限。

## 从源码安装

首次安装请按下面的步骤运行 `make app`。已安装的用户可以直接[在原位置更新](#更新与移除)。

发布包只提供源码。构建使用 Mac 自带的系统框架和 Swift 工具链，无第三方依赖，无需付费 Apple 开发者会员。

运行目标为 macOS 14 或更高版本。构建需要 **Swift 6** 工具链，可使用配套的 [Command Line Tools for Xcode](https://developer.apple.com/documentation/xcode/installing-the-command-line-tools/) 或完整 Xcode。系统能否安装相应的工具链取决于 macOS 具体版本。当前已在 Apple 芯片 Mac 上验证。

1. 如果尚未安装开发工具，在「终端」运行 `xcode-select --install`，等安装完成。运行 `swift --version` 确认版本。
2. 在终端输入 `cd `（留一个空格），将解压后的文件夹拖进终端并回车。确认当前目录下有 `Makefile`，然后运行下面的命令。

   ```sh
   make app && open -R build/CommandTab.app
   ```

3. 访达会选中生成的应用。将整个 `CommandTab.app` 移到你准备长期保留的文件夹，例如「应用程序」或自己的工具目录，**从最终位置首次打开**。应用从自身包内加载资源，移出源码目录后即可删除源码。
4. [允许 CommandTab 使用辅助功能](#允许使用辅助功能)。请避免让多个工具同时接管 ⌘ Tab。

`make app` 会在本机编译当前架构的程序，打包图标和中英文资源，再签名并校验。默认使用临时签名，也可[指定签名身份](#使用证书签名)。`make app` 不会启动程序或重置权限。

### 允许使用辅助功能

从 **0.5.5** 起，如果启动时尚未获得授权，CommandTab 会尝试直接打开「系统设置 → 隐私与安全性 → 辅助功能」。如果没有跳到这一页，请按这个路径手动进入。打开列表中 CommandTab 旁边的开关。

临时提示卡会显示当前运行的应用版本和路径。空间足够时，箭头会指向系统设置窗口。点「在访达中显示」可核对路径。如果列表里没有它，点系统设置中的 **＋**，选中这份 `CommandTab.app`。

CommandTab 约每两秒用 `AXIsProcessTrusted()` 检查一次当前进程的授权状态。授权后，提示卡会自动收起。手动点「关闭」后，程序会继续检查，本次运行不会再次弹出提示卡。

若开关已打开而提示卡一直没有消失，请参阅[辅助功能故障排查](#更新后重新允许辅助功能仍无效)。

### 登录时打开

习惯手动启动的话，可以跳过这一节。登录引导只在运行 `--login-guide` 命令时出现，使用与辅助功能引导相同的提示卡。它需要 **0.5.4 或更新版本**。如果安装的是 0.5.3，请[先更新](#更新与移除)。

安装后，使用引导无需源码或开发工具。如果应用位于系统「应用程序」文件夹，在终端的任意目录运行以下命令。

```sh
/Applications/CommandTab.app/Contents/MacOS/CommandTab --login-guide
```

如果应用位于个人「应用程序」文件夹或其他位置，用引号括住完整的可执行文件路径。按实际位置选择一行运行。

```sh
"$HOME/Applications/CommandTab.app/Contents/MacOS/CommandTab" --login-guide
"$HOME/Mac Tools/CommandTab.app/Contents/MacOS/CommandTab" --login-guide
```

命令会启动一个临时的独立进程，打开「系统设置 → 通用 → 登录项与扩展」（macOS 14 中叫「登录项」）。如果系统已确认 CommandTab 启用了登录时打开，引导就不会弹出提示卡。否则，提示卡会显示这份应用的版本和路径。点「在访达中显示」即可选中它。

在[「登录时打开」](https://support.apple.com/zh-cn/guide/mac-help/mh15189/mac)下点 **＋**，选中实际安装的 `CommandTab.app`。要取消自动启动，选中它再点 **−**。引导不会修改登录项。

提示卡显示期间，引导约每秒读取一次 CommandTab 自身的登录项状态（`SMAppService.mainApp.status`）。系统确认启用后，提示卡会自动关闭。手动添加后，系统可能不会同步这一状态。**如果列表里已有 CommandTab，点「关闭」即可，无需重复添加。**

在源码目录运行 `make login-guide` 时，若自动找到一份应用，终端会先显示路径。只在确认是自己信任的副本时输入 `y`，直接回车会取消。多份副本或非交互调用请用 `make login-guide APP="/Applications/CommandTab.app"` 指定实际路径。工具会拒绝低于 0.5.4 的版本，并在打开前核对签名完整性。临时签名无法证明应用来自谁。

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

检测到**调度中心**或**「显示桌面」**时，CommandTab 会收起面板并取消未确认的选择。此时按 ⌘ Tab 不切换窗口，也不显示空桌面提示。退出后重新按 ⌘ Tab 即可。已经完成的切换保持不变。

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

### 查询版本

用本次更新后的源码编译 CommandTab，即可通过 `--version` 查询版本。**旧构建（包括早期同为构建号 13 的副本）可能忽略这个参数，直接启动切换器。** 不确定时请用下方的 `plutil`。

```sh
/Applications/CommandTab.app/Contents/MacOS/CommandTab --version
```

本次构建会输出 `CommandTab 0.5.7 (build 14)` 后退出。结果只对应指定路径下的副本。要确认正在运行的是哪一份，请在源码目录运行 `make locations`。

如需在不启动应用的情况下读取版本号和构建号，请按实际安装位置调整路径，依次运行以下两条命令。

```sh
plutil -extract CFBundleShortVersionString raw "/Applications/CommandTab.app/Contents/Info.plist"
plutil -extract CFBundleVersion raw "/Applications/CommandTab.app/Contents/Info.plist"
```

### 查询状态

从 **0.5.3** 起，脚本或 agent 可以在任意目录查询已安装的应用。请按实际安装位置调整路径。

```sh
/Applications/CommandTab.app/Contents/MacOS/CommandTab --status
```

命令输出一行 JSON 后立即退出，不启动切换器，不打开任何引导，也不请求辅助功能授权。

```json
{"animateMenuBarIcon":true,"running":true,"showMenuBarIcon":true}
```

`running` 查询其他同标识进程。发现实例返回 `true`，**登录引导也算在内**。图形会话可见但当前查询未发现实例时返回 `false`，受限环境仍可能漏报。未发现实例且图形会话不可见时返回 `null`（未知）。这个字段无法判断快捷键是否生效，也不能作为清理授权的依据。可在源码目录运行 `make locations` 核对路径和版本。

另两项返回图标和动效的偏好值，未设置时返回默认值。临时退出菜单、警告图标或「减弱动态效果」都可能影响实际显示。

### 切换节奏与布局

如果快速切换时面板偶尔闪一下，可以试着把 [CommandTab.swift](Sources/CommandTab/CommandTab.swift) 里的 `.milliseconds(110)` 改成 `.milliseconds(180)`。面板会晚 70 毫秒出现，松开 ⌘ 仍然立即确认切换。

| 想调整什么 | 去哪里改 |
| --- | --- |
| 按住 Tab 多久开始轮换、轮换如何加速 | [HotKeys.swift](Sources/CommandTab/HotKeys.swift) 的 `Session.press` 和 `Session.tick` |
| 卡片大小、每行最多显示几项 | [PanelLayout.swift](Sources/CommandTab/PanelLayout.swift) 的 `cardSize` 和 `maxColumns` |
| 淡入和淡出时长 | [SwitcherPanel.swift](Sources/CommandTab/SwitcherPanel.swift) 的 `Fade.Direction.duration` |

部分[测试](Tests/CommandTabTests)会核对默认参数。以上面的显示延迟为例，改动后也要更新 [WindowStoreTests.swift](Tests/CommandTabTests/WindowStoreTests.swift) 里的预期延迟。检查改动后运行 `make test`，再[更新已安装的应用](#更新与移除)。

## 权限和隐私

CommandTab 只需要辅助功能授权。你可以随时在系统设置中撤销授权。

- 全局事件过滤器读取按下和松开事件的键码以识别 Tab，并检查修饰键和 Tab 的重复状态。其他键直接放行。程序不提取输入字符，不保存按键记录。
- 窗口识别使用辅助功能接口和系统窗口元数据。为了识别[助手进程](Sources/CommandTab/WindowSource.swift)持有的窗口，程序还会核对父进程 ID 和应用包路径。界面显示窗口标题和应用图标。最近使用历史只在内存中保留，最多 512 个窗口标识。
- 不截屏，不请求录屏或输入监控权限，不联网，不收集遥测，不添加登录项。

## 更新与移除

从 **Code → Download ZIP** 下载新版，解压并[审核新版源码](#编译前请先审核源码)。在终端输入 `cd `（留一个空格），把包含 `Makefile` 的**新解压的源码文件夹**拖进终端并回车。趁 CommandTab 还在运行，先执行以下命令。

```sh
make locations
```

引导卡显示版本号。同一版本的不同构建可以用 `make locations` 区分。**0.5.6（构建号 13）** 精简了两张引导卡，构建号 12 起增加了重置授权前的进程复核。

记下要更新的应用的完整路径。列表会显示 `~/Applications` 和 `/Applications` 第一层的应用，以及其他位置正在运行的副本，包括版本和运行状态。如果应用放在其他文件夹且已退出，请在访达中确认路径。

**退出要更新的那份 CommandTab，并关闭它的引导。** 如果新程序不满足旧程序的签名要求，更新会[重置辅助功能授权](#哪些更新会重置辅助功能授权)。这种情况下，请先退出当前用户下的**所有同标识副本**并关闭相关引导。

在新版源码目录选择下面一条命令运行。退出后，如果 `make locations` 仍然只找到你要更新的那一份，直接运行以下命令。

```sh
make update
```

要指定某份应用，请设置 `APP`。例如，应用在系统「应用程序」文件夹时，运行以下命令。

```sh
make update APP="/Applications/CommandTab.app"
```

如果应用在自定义文件夹，即使运行时能被列出，退出后也请指定路径。路径含空格时请保留引号。

```sh
make update APP="$HOME/Mac Tools/CommandTab.app"
```

也可以使用相对于新版源码目录（含 Makefile）的路径。例如，源码目录和 `Mac Tools` 在同一层时，先用第一条命令核对目标路径，确认无误再运行第二条。

```sh
make locations APP="../Mac Tools/CommandTab.app"
make update APP="../Mac Tools/CommandTab.app"
```

`make update` 会重新编译并在原位置替换应用，**不会自动启动应用**。更新成功后，请在访达中从原路径重新打开它。如果授权已重置，请[重新允许辅助功能](#允许使用辅助功能)。无需手动搬动新应用。

指定的应用必须存在，所在文件夹需要可写。路径错误时更新会停止。省略 `APP` 时，`make update` 若发现多个候选就会停止。只有找不到其他候选时，才会选用当前源码目录中未运行的 `build/CommandTab.app`。

`make update` 会签名并校验新应用，内容完全一致时跳过替换。程序仍在运行、目标版本更高或同版本构建号更高时，拒绝覆盖。命令不会下载代码或退出应用。

替换前，旧版会备份到**新版源码目录下的 `.build/`**。如需保留备份，请先把它移到别处，再删除源码文件夹。

### 哪些更新会重置辅助功能授权

`make update` 会自动检查新程序是否满足已安装程序的[签名要求（designated requirement）](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements)。macOS 用这条规则判断两次构建的程序是否属于同一应用。

- **要求匹配**时，即使版本号变化，也会保留原有授权记录。
- **确认不匹配**时，只有成功替换应用后，更新工具才会执行 `/usr/bin/tccutil reset Accessibility local.commandtab.CommandTab`。重新打开应用后，需要你亲自授权。
- **比较出错**时，更新会在替换前停止，原有授权记录不变。

仅在签名不兼容、准备重置时，更新工具会用当前用户的进程名复核系统应用列表，不读取命令行参数。检测到名为 `CommandTab` 的进程或无法完成复核时，工具会停止，不会重置授权。同名的其他程序也可能让更新暂停。若已替换应用，终端会说明安装已完成。

重置仅限当前用户对 `local.commandtab.CommandTab` 的辅助功能授权，影响**所有同标识副本**。登录项不变。内容相同、构建或替换失败、仅运行 `make app`、启动时缺少授权，都不会触发重置。

临时签名与具体构建绑定。即使版本号相同，换一个源码目录编译也可能使签名变化。如果更新保留了授权记录，先试 ⌘ Tab，切换正常就无需改权限。

### 使用证书签名

使用命令行工具在本机编译时，无需安装完整 Xcode，也无需注册 Apple 开发者账户。只发布源码同样无需付费会员。可在完整 Xcode 中使用[免费 Apple 账户的 Personal Team](https://developer.apple.com/help/account/basics/about-your-developer-account/) 进行本机开发。若创建了可用的 [Apple Development 签名身份](https://developer.apple.com/help/account/certificates/certificates-overview/)，可以按下文复用。选择 Sign to Run Locally 仍然使用临时签名。对外分发已编译应用时使用的 Developer ID 和公证另有要求。

如果已有 Apple Development 签名身份，运行 `security find-identity -v -p codesigning` 查看可用身份。首次构建和后续更新都可以通过 `SIGN_IDENTITY` 指定同一证书。下例中的占位符请换成实际的证书指纹。

```sh
make update APP="$HOME/Applications/CommandTab.app" SIGN_IDENTITY="YOUR_CERTIFICATE_FINGERPRINT"
```

保持签名身份一致有助于系统识别更新。首次更换签名身份时仍可能需要重新授权。若指定的身份不可用，或即将用临时签名覆盖有证书签名的应用，构建会停止。

### 更新后重新允许辅助功能仍无效

先点「在访达中显示」核对当前运行的副本。打开开关后等几秒，若仍有提示，请退出并重新打开该副本。同名条目可能来自旧版。如果更新工具已经清除了旧授权，通常只需重新允许一次。

重新允许后仍无效时，先退出所有 CommandTab 副本并关闭引导。即使系统设置里无法删除条目，也可以按 [Apple 的说明](https://developer.apple.com/documentation/xcode/resetting-access-to-protected-resources-in-macos)，在终端中仅重置 CommandTab 的辅助功能记录。

```sh
tccutil reset Accessibility local.commandtab.CommandTab
```

这会影响使用同一应用标识的所有副本。从安装位置重新打开应用，在「隐私与安全性 → 辅助功能」中允许 CommandTab。列表没有它时，点 **＋** 选中该副本。登录项独立管理，无需重新添加。

### 移除 CommandTab

退出应用，移除自行添加的[登录项](#登录时打开)，在辅助功能列表关闭 CommandTab，再将应用移到废纸篓。

## 兼容性与测试

特殊窗口可能缺失或无法置前。已有「系统设置」和「密码」可见却无法切入的反馈。Steam 主窗口已能列出，助手进程持有多个窗口时的焦点顺序仍需核实。全屏、跨桌面和外接显示器的表现也可能因应用而异。

[调度中心和「显示桌面」的识别](Sources/CommandTab/SystemOverview.swift)依赖系统窗口的所属进程、层级和位置。不同 macOS 版本、台前调度或多屏布局可能影响识别。此项检查只在按键、等待切换或显示提示期间运行，无需额外权限。

开发者可在已登录图形桌面的 Mac 上运行 `make test`，检查窗口切换、引导卡片的布局和状态处理。测试使用本进程的不可见窗口和模拟按键，读取窗口层级与边界，不向其他应用发送按键。[报告校验工具](Tools/CheckTestReports.swift)会按已编译的测试清单逐项核对两组报告。任何跳过、失败或缺失的用例都会使校验失败。若桌面测试被跳过，请登录 Mac 图形桌面后在终端重跑 `make test`。`make test-package` 会用临时签名副本检查安装路径、版本比较和签名变化，并模拟引导启动与权限重置。安装无需运行测试。

## 许可证

Copyright © 2026 CommandTab contributors

CommandTab 采用 [GNU 通用公共许可证第 3 版](LICENSE)（`GPL-3.0-only`）。你可以按该许可证使用、修改和再分发本软件。分发修改版时须保留相关声明，标明修改及日期，并遵守同一许可的相应源码提供要求。软件按现状提供，不作担保。完整条款见 [LICENSE](LICENSE)。
