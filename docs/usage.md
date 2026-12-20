# Terminal commands and window behavior

[CommandTab home](../README.md) · [简体中文](usage.zh-CN.md)

[Menu bar icon](#menu-bar-icon) · [Open at login](#open-at-login) · [Version](#check-the-version) · [JSON status](#check-status) · [Window behavior](#window-behavior)

Run the app commands from any folder. The examples assume CommandTab is in Applications. Replace the path if you installed it elsewhere. Only the optional `make` commands require the source folder.

## Menu bar icon

Starting with 0.5.3, you can change either setting in Terminal. Both are on by default. CommandTab checks for changes about every two seconds and remembers your choices across launches. No restart or rebuild is needed.

| Action | Terminal command |
| --- | --- |
| Hide the icon | `defaults write local.commandtab.CommandTab ShowMenuBarIcon -bool false` |
| Show the icon | `defaults write local.commandtab.CommandTab ShowMenuBarIcon -bool true` |
| Turn off the icon animation | `defaults write local.commandtab.CommandTab AnimateMenuBarIcon -bool false` |
| Turn on the icon animation | `defaults write local.commandtab.CommandTab AnimateMenuBarIcon -bool true` |
| Reset icon visibility | `defaults delete local.commandtab.CommandTab ShowMenuBarIcon` |
| Reset icon animation | `defaults delete local.commandtab.CommandTab AnimateMenuBarIcon` |

Hiding the icon keeps ⌘ Tab working. The warning triangle still appears if Accessibility access is missing or the shortcut stops working.

To quit with the icon hidden, open the running app again in Finder. The icon returns until your next ⌘ Tab. Click it and choose **Quit CommandTab**. You can also select CommandTab in [Activity Monitor](https://support.apple.com/guide/activity-monitor/quit-a-process-actmntr1002/mac) and choose **Stop → Quit**. In Terminal, `pkill -TERM -x -u "$(id -u)" CommandTab` stops all processes named exactly `CommandTab` under your account.

When the window list appears, the two windows in the icon slide past each other once and stay still until you release ⌘ or pick a window. Quick taps, empty desktops, hidden icons and Reduce Motion skip the animation. The animation setting only affects the menu bar icon.

Hover over the warning triangle for details. If the shortcut has been returned to macOS, quit and reopen CommandTab to try again. For an access warning, [check the installed copy](updating.md#grant-accessibility-access).

## Open at login

Skip this section if you prefer to start CommandTab manually. The login guide appears only when you run `--login-guide` and uses the same card as the Accessibility guide. It requires **0.5.4 or later**. If you have 0.5.3, [update first](updating.md).

Once installed, the guide needs no source folder or developer tools. For an app in Applications, run this command from any directory in Terminal.

```sh
/Applications/CommandTab.app/Contents/MacOS/CommandTab --login-guide
```

For another location, quote the full executable path. Use the line that matches your installation.

```sh
"$HOME/Applications/CommandTab.app/Contents/MacOS/CommandTab" --login-guide
"$HOME/Mac Tools/CommandTab.app/Contents/MacOS/CommandTab" --login-guide
```

The command starts a separate, temporary process and opens **System Settings → General → Login Items & Extensions** (**Login Items** on macOS 14). If macOS already reports CommandTab as enabled, no card appears. Otherwise, the card shows the version and path. **Show in Finder** selects that copy.

Under [Open at Login](https://support.apple.com/guide/mac-help/mh15189/mac), click **+** and select your installed `CommandTab.app`. To remove it, select the entry and click **−**. The guide never adds or removes login items.

While the card is visible, the guide reads only CommandTab’s own login status (`SMAppService.mainApp.status`) about once a second. It closes when macOS confirms the app is enabled. Manual additions may not appear in that status. **If CommandTab is already listed, click Close. Don’t add it again.**

When `make login-guide` finds one copy automatically, check its path. Type `y` only if you trust that copy. Press Return to cancel. For multiple copies or a non-interactive shell, specify a trusted path with `make login-guide APP="/Applications/CommandTab.app"`. The tool rejects versions older than 0.5.4 and checks the signature before opening the app. An ad hoc signature cannot establish who built the app.

## Check the version

**Older copies, including an earlier build 13, may ignore the flag and start the switcher.** If unsure, use `plutil` below.

```sh
/Applications/CommandTab.app/Contents/MacOS/CommandTab --version
```

The command prints the version and exits, for example `CommandTab 0.5.7 (build 15)`. The result describes only the copy at the specified path. To see which copy is running, use `make locations` in the source folder.

To read the version and build number without launching the app, adjust the path as needed and run both commands.

```sh
plutil -extract CFBundleShortVersionString raw "/Applications/CommandTab.app/Contents/Info.plist"
plutil -extract CFBundleVersion raw "/Applications/CommandTab.app/Contents/Info.plist"
```

## Check status

From **0.5.3** onward, scripts and agents can query the installed app from any directory. Adjust the path if needed.

```sh
/Applications/CommandTab.app/Contents/MacOS/CommandTab --status
```

The command prints one line of JSON and exits. It doesn’t start the switcher, open either guide or request Accessibility access.

```json
{"animateMenuBarIcon":true,"running":true,"showMenuBarIcon":true}
```

`running` is `true` when the caller sees another process with the same bundle identifier. **The login guide also counts.** A value of `false` means the caller can see the graphical session but found no instance. A restricted caller can still miss one. If neither an instance nor the session is visible, the value is `null` (unknown). This field cannot confirm shortcut availability or a safe permission reset. Use `make locations` for paths and versions.

The other fields report preferences, including defaults. A temporary menu, a warning or Reduce Motion can change what you actually see.

## Window behavior

Run only one switcher that handles ⌘ Tab at a time. Other shortcuts such as ⌘ C, ⌘ V and ⌥ Tab pass through.

Menus and notices follow your Mac’s language preference for English or Chinese. App names and window titles appear in their original language.

The panel respects Reduce Motion. It lists windows on the current desktop of each display, skips hidden and minimized windows, and shows a short notice when the list is empty.

When CommandTab detects **Mission Control** or **Show Desktop**, it closes the panel and cancels any pending selection. Pressing ⌘ Tab in either view leaves windows in place and skips the empty desktop notice. Press ⌘ Tab again after leaving the view to resume switching. Completed switches stay in effect.

Holding Tab starts cycling after 430 ms. The interval starts at 240 ms and falls to 120 ms between one and 2.5 seconds of holding Tab. Releasing Tab pauses cycling and resets the speed. Releasing ⌘ commits the selection. Click a card to switch immediately.

Switching apps or changing to a different Tab shortcut cancels the selection. Adding Shift, Option, Control or Fn while holding ⌘ Tab also stops cycling. Release Tab before pressing the new shortcut.

The panel stays on the display where the pointer was when you started. A long list scrolls by whole rows. A Space or display configuration change cancels the current selection. An empty desktop notice may mention minimized windows from other Spaces. CommandTab leaves them in the Dock.

## Compatibility

Some windows may be missing or resist activation. System Settings and Passwords have been reported to appear in the list without coming to the front. Steam's main window has appeared in the list, but focus order for multiple helper-owned windows still needs verification. Full-screen windows, Spaces and multiple displays can behave differently across apps.

[Mission Control and Show Desktop detection](../Sources/CommandTab/SystemOverview.swift) uses the owner, layer and bounds of system windows. These signals may vary with macOS versions, Stage Manager and display layouts. CommandTab checks them only during a switch or while a notice is visible. This requires no additional permissions.
