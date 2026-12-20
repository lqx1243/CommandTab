# 终端命令与窗口行为

[返回首页](../README.zh-CN.md) · [English](usage.md)

[菜单栏图标](#菜单栏图标) · [登录时打开](#登录时打开) · [版本](#查询版本) · [JSON 状态](#查询状态) · [窗口行为](#窗口行为)

应用包内的命令可以从任意目录执行。示例假设应用位于「应用程序」文件夹，安装在别处时请替换路径。只有可选的 `make` 命令需要在源码目录运行。

## 菜单栏图标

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

将鼠标移到警告三角形上可查看原因。若提示快捷键已交回系统，退出再打开即可重新尝试接管。若提示缺少辅助功能授权，请[核对正在运行的副本](updating.zh-CN.md#允许使用辅助功能)。

## 登录时打开

习惯手动启动的话，可以跳过这一节。登录引导只在运行 `--login-guide` 命令时出现，使用与辅助功能引导相同的提示卡。它需要 **0.5.4 或更新版本**。如果安装的是 0.5.3，请[先更新](updating.zh-CN.md)。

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

## 查询版本

**旧构建（包括早期同为构建号 13 的副本）可能忽略这个参数，直接启动切换器。** 不确定时请用下方的 `plutil`。

```sh
/Applications/CommandTab.app/Contents/MacOS/CommandTab --version
```

命令输出版本和构建号后退出，例如 `CommandTab 0.5.7 (build 15)`。结果只对应指定路径下的副本。要确认正在运行的是哪一份，请在源码目录运行 `make locations`。

如需在不启动应用的情况下读取版本号和构建号，请按实际安装位置调整路径，依次运行以下两条命令。

```sh
plutil -extract CFBundleShortVersionString raw "/Applications/CommandTab.app/Contents/Info.plist"
plutil -extract CFBundleVersion raw "/Applications/CommandTab.app/Contents/Info.plist"
```

## 查询状态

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

## 窗口行为

请避免让多个切换器同时接管 ⌘ Tab。普通 Tab、⌥ Tab、⌘ C、⌘ V 等按键照常使用。

菜单和提示跟随系统的中英文语言偏好。应用名称和窗口标题保留原文。

面板遵循系统的「减弱动态效果」设置，只列出各显示器当前桌面的窗口，跳过已最小化、隐藏的窗口。若没有候选窗口，会给出简短提示。

检测到**调度中心**或**「显示桌面」**时，CommandTab 会收起面板并取消未确认的选择。此时按 ⌘ Tab 不切换窗口，也不显示空桌面提示。退出后重新按 ⌘ Tab 即可。已经完成的切换保持不变。

按住 Tab 约 430 毫秒后开始轮换。间隔从 240 毫秒起，按满 1 秒后逐渐缩短，2.5 秒后最快每 120 毫秒一项。松开 Tab 暂停并重置加速，松开 ⌘ 确认。点击卡片会立即切换。

选择期间如果切到其他应用，或松开 Tab 后改按 ⌘ ⇧ Tab 等组合，当前选择就会取消。已经按住 ⌘ Tab 时再加 ⇧、⌥、⌃ 或 Fn 也会停止轮换。要让系统处理新的组合，请松开 Tab 再按一次。

面板留在开始按键时鼠标所在的屏幕。窗口过多时按整行滚动。中途切换桌面或改变显示器配置会取消选择。空桌面提示可能提到其他桌面上的最小化窗口，CommandTab 会让它们留在程序坞。

## 兼容性

特殊窗口可能缺失或无法置前。已有「系统设置」和「密码」可见却无法切入的反馈。Steam 主窗口已能列出，助手进程持有多个窗口时的焦点顺序仍需核实。全屏、跨桌面和外接显示器的表现也可能因应用而异。

[调度中心和「显示桌面」的识别](../Sources/CommandTab/SystemOverview.swift)依赖系统窗口的所属进程、层级和位置。不同 macOS 版本、台前调度或多屏布局可能影响识别。此项检查只在按键、等待切换或显示提示期间运行，无需额外权限。
