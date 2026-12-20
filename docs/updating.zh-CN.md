# 更新、排障与移除

[返回首页](../README.zh-CN.md) · [English](updating.md)

[原地更新](#原地更新) · [授权](#允许使用辅助功能) · [授权排障](#更新后重新允许辅助功能仍无效) · [签名](#使用证书签名) · [移除](#移除-commandtab)

## 原地更新

从 **Code → Download ZIP** 下载新版，解压并[审核新版源码](development.zh-CN.md#审核源码)。在终端输入 `cd `（留一个空格），把包含 `Makefile` 的**新解压的源码文件夹**拖进终端并回车。趁 CommandTab 还在运行，先执行以下命令。

```sh
make locations
```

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

若看到 `running unknown`，请登录 Mac 后在终端重试。更新工具也会拒绝符号链接、其他应用和无法比较的版本。

## 允许使用辅助功能

从 **0.5.5** 起，如果启动时尚未获得授权，CommandTab 会尝试直接打开「系统设置 → 隐私与安全性 → 辅助功能」。如果没有跳到这一页，请按这个路径手动进入。打开列表中 CommandTab 旁边的开关。

临时提示卡会显示当前运行的应用版本和路径。空间足够时，箭头会指向系统设置窗口。点「在访达中显示」可核对路径。如果列表里没有它，点系统设置中的 **＋**，选中这份 `CommandTab.app`。

CommandTab 约每两秒用 `AXIsProcessTrusted()` 检查一次当前进程的授权状态。授权后，提示卡会自动收起。手动点「关闭」后，程序会继续检查，本次运行不会再次弹出提示卡。

若开关已打开而提示卡一直没有消失，请参阅[辅助功能故障排查](#更新后重新允许辅助功能仍无效)。

## 更新后重新允许辅助功能仍无效

先点「在访达中显示」核对当前运行的副本。打开开关后等几秒，若仍有提示，请退出并重新打开该副本。同名条目可能来自旧版。如果更新工具已经清除了旧授权，通常只需重新允许一次。

重新允许后仍无效时，先退出所有 CommandTab 副本并关闭引导。即使系统设置里无法删除条目，也可以按 [Apple 的说明](https://developer.apple.com/documentation/xcode/resetting-access-to-protected-resources-in-macos)，在终端中仅重置 CommandTab 的辅助功能记录。

```sh
tccutil reset Accessibility local.commandtab.CommandTab
```

这会影响使用同一应用标识的所有副本。从安装位置重新打开应用，在「隐私与安全性 → 辅助功能」中允许 CommandTab。列表没有它时，点 **＋** 选中该副本。登录项独立管理，无需重新添加。

## 哪些更新会重置辅助功能授权

`make update` 会自动检查新程序是否满足已安装程序的[签名要求（designated requirement）](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements)。macOS 用这条规则判断两次构建的程序是否属于同一应用。

- **要求匹配**时，即使版本号变化，也会保留原有授权记录。
- **确认不匹配**时，只有成功替换应用后，更新工具才会执行 `/usr/bin/tccutil reset Accessibility local.commandtab.CommandTab`。重新打开应用后，需要你亲自授权。
- **比较出错**时，更新会在替换前停止，原有授权记录不变。

仅在签名不兼容、准备重置时，更新工具会用当前用户的进程名复核系统应用列表，不读取命令行参数。检测到名为 `CommandTab` 的进程或无法完成复核时，工具会停止，不会重置授权。同名的其他程序也可能让更新暂停。若已替换应用，终端会说明安装已完成。

重置仅限当前用户对 `local.commandtab.CommandTab` 的辅助功能授权，影响**所有同标识副本**。登录项不变。内容相同、构建或替换失败、仅运行 `make app`、启动时缺少授权，都不会触发重置。

临时签名与具体构建绑定。即使版本号相同，换一个源码目录编译也可能使签名变化。如果更新保留了授权记录，先试 ⌘ Tab，切换正常就无需改权限。

## 使用证书签名

使用命令行工具在本机编译时，无需安装完整 Xcode，也无需注册 Apple 开发者账户。只发布源码同样无需付费会员。可在完整 Xcode 中使用[免费 Apple 账户的 Personal Team](https://developer.apple.com/help/account/basics/about-your-developer-account/) 进行本机开发。若创建了可用的 [Apple Development 签名身份](https://developer.apple.com/help/account/certificates/certificates-overview/)，可以按下文复用。选择 Sign to Run Locally 仍然使用临时签名。对外分发已编译应用时使用的 Developer ID 和公证另有要求。

如果已有 Apple Development 签名身份，运行 `security find-identity -v -p codesigning` 查看可用身份。首次构建和后续更新都可以通过 `SIGN_IDENTITY` 指定同一证书。下例中的占位符请换成实际的证书指纹。

```sh
make update APP="$HOME/Applications/CommandTab.app" SIGN_IDENTITY="YOUR_CERTIFICATE_FINGERPRINT"
```

保持签名身份一致有助于系统识别更新。首次更换签名身份时仍可能需要重新授权。若指定的身份不可用，或即将用临时签名覆盖有证书签名的应用，构建会停止。

## 撤销辅助功能权限

在「系统设置 → 隐私与安全性 → 辅助功能」关闭 CommandTab 的开关即可撤销授权，无需删除列表项。[Apple 使用说明](https://support.apple.com/zh-cn/guide/mac-help/mh43185/27/mac/27)

## 移除 CommandTab

退出应用，移除自行添加的[登录项](usage.zh-CN.md#登录时打开)，在辅助功能列表关闭 CommandTab，再将应用移到废纸篓。
