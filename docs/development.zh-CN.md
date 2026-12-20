# 源码审核、定制与测试

[返回首页](../README.zh-CN.md) · [English](development.md)

[审核源码](#审核源码) · [权限和隐私](#权限和隐私) · [切换节奏与布局](#切换节奏与布局) · [测试](#测试)

## 审核源码

> [!IMPORTANT]
> **运行任何构建或测试命令前，请先自行审核这次下载的源码。** 构建脚本可以在你的 Mac 上执行命令。获得辅助功能授权后，CommandTab 可以过滤全局按键事件，并将其他应用的窗口置前。

- 检查 [Makefile](../Makefile)、[打包脚本](../Tools/PackageApp.swift) 和 [Package.swift](../Package.swift)，确认有没有意料之外的命令、下载或依赖。
- 检查[应用源码](../Sources/CommandTab)，尤其是[按键过滤](../Sources/CommandTab/HotKeys.swift)、[窗口处理](../Sources/CommandTab/DesktopWindow.swift)和[辅助功能与登录引导](../Sources/CommandTab/SettingsGuide.swift)。留意记录按键、保存窗口标题、向外发送数据等恶意或异常行为。
- 如果打算运行测试，也请先审核[应用测试](../Tests/CommandTabTests)、[打包工具测试](../Tools/PackageAppTests.swift)和[报告校验工具](../Tools/CheckTestReports.swift)。

**自行检查并确认可信后，再在本机编译你审核过的那份源码。** 如有疑虑，请先停止，不要编译、运行或授予权限。

## 权限和隐私

CommandTab 只需要辅助功能授权。你可以随时在系统设置中撤销授权。

- 全局事件过滤器读取按下和松开事件的键码以识别 Tab，并检查修饰键和 Tab 的重复状态。其他键直接放行。程序不提取输入字符，不保存按键记录。
- 窗口识别使用辅助功能接口和系统窗口元数据。为了识别[助手进程](../Sources/CommandTab/WindowSource.swift)持有的窗口，程序还会核对父进程 ID 和应用包路径。界面显示窗口标题和应用图标。最近使用历史只在内存中保留，最多 512 个窗口标识。
- 不截屏，不请求录屏或输入监控权限，不联网，不收集遥测，不添加登录项。

## 本地构建

`make app` 会在本机编译当前架构的程序，打包图标和中英文资源，再签名并校验。默认使用临时签名，也可[指定签名身份](updating.zh-CN.md#使用证书签名)。`make app` 不会启动程序或重置权限。

构建使用本地的 [SVG 图标](../Resources/AppIcon.svg)和[翻译资源](../Resources)。要单独构建测试副本，可指定新路径，例如 `make app APP="build/Preview/CommandTab.app"`。更新已安装的应用请走[原地更新流程](updating.zh-CN.md)，这样才能备份旧版。

## 切换节奏与布局

如果快速切换时面板偶尔闪一下，可以试着把 [CommandTab.swift](../Sources/CommandTab/CommandTab.swift) 里的 `.milliseconds(110)` 改成 `.milliseconds(180)`。面板会晚 70 毫秒出现，松开 ⌘ 仍然立即确认切换。

| 想调整什么 | 去哪里改 |
| --- | --- |
| 按住 Tab 多久开始轮换、轮换如何加速 | [HotKeys.swift](../Sources/CommandTab/HotKeys.swift) 的 `Session.press` 和 `Session.tick` |
| 卡片大小、每行最多显示几项 | [PanelLayout.swift](../Sources/CommandTab/PanelLayout.swift) 的 `cardSize` 和 `maxColumns` |
| 淡入和淡出时长 | [SwitcherPanel.swift](../Sources/CommandTab/SwitcherPanel.swift) 的 `Fade.Direction.duration` |

部分[测试](../Tests/CommandTabTests)会核对默认参数。以上面的显示延迟为例，改动后也要更新 [WindowStoreTests.swift](../Tests/CommandTabTests/WindowStoreTests.swift) 里的预期延迟。检查改动后运行 `make test`，再[更新已安装的应用](updating.zh-CN.md)。

## 测试

安装时可以跳过测试。先审核测试代码，再登录 Mac 图形桌面，在源码目录运行以下命令。

```sh
make test
make test-package
```

`make test` 包含快捷键过滤、通知注册、排队与取消、面板时序、卡片点击、最近使用顺序、窗口匹配、最小化、空桌面、多行布局、圆角阴影、动画中断，以及登录引导的布局和关闭测试。同名多窗口测试在独立测试进程中创建三个不可见的 AppKit 窗口，通过辅助功能接口核对选中的实际窗口。测试还会读取当前窗口的层级、进程和几何信息，不读取其他应用的窗口标题，不接管系统快捷键。[报告校验工具](../Tools/CheckTestReports.swift)会按已编译的测试清单逐项核对两组报告。任何跳过、失败或缺失的用例都会使校验失败。若桌面测试被跳过，请登录 Mac 图形桌面后在终端重跑 `make test`。

`make test-package` 使用临时签名应用包和模拟的运行状态，检查路径选择、引导确认、版本比较、签名要求和替换顺序。测试只记录哪些情况下应重置，不会执行真实授权重置。

## 许可证

CommandTab 采用 [GNU 通用公共许可证第 3 版](../LICENSE)（`GPL-3.0-only`）。你可以按该许可证使用、修改和再分发本软件。分发修改版时须保留相关声明，标明修改及日期，并遵守同一许可的相应源码提供要求。软件按现状提供，不作担保。完整条款见 [LICENSE](../LICENSE)。
