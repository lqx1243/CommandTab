<img src="docs/app-icon.png" width="88" height="88" alt="Two overlapping windows">

# CommandTab

[简体中文](README.zh-CN.md)

CommandTab is a lightweight macOS menu bar app. Use **⌘ Tab** to switch between individual windows, even within the same app.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/switcher-en-dark.png">
  <img src="docs/switcher-en-light.png" width="764" alt="CommandTab shows two Finder windows, Documents and Downloads, and Meeting Notes.txt in TextEdit. Downloads is selected.">
</picture>

Hold ⌘ and tap Tab to select a window. In this example, releasing ⌘ brings the **Downloads** window to the front.

The menu contains only **Quit CommandTab**. From Terminal, you can [open the optional login guide](#open-at-login), [control the menu bar icon and its animation](#menu-bar-icon), [check the version](#check-the-version) or [check status as JSON](#check-status). You can also [customize timing and layout in the source](#timing-and-layout).

CommandTab is written in Swift with AppKit. AI tools assisted with development.

## Review the code before building

Download the source from **Code → Download ZIP** on the repository page and unzip it, or clone the repository.

> [!IMPORTANT]
> **Review the exact source you downloaded before running any build or test command.** Build scripts can execute code on your Mac. Once you grant Accessibility access, CommandTab can filter keyboard events across apps and bring windows to the front.

- Check [Makefile](Makefile), the [packaging script](Tools/PackageApp.swift) and [Package.swift](Package.swift) for unexpected commands, downloads or dependencies.
- Inspect the [app source](Sources/CommandTab), especially the [keyboard filter](Sources/CommandTab/HotKeys.swift), [window handling](Sources/CommandTab/DesktopWindow.swift) and [Accessibility and login guides](Sources/CommandTab/SettingsGuide.swift). Look for malicious or unexpected behavior such as recording keystrokes, saving window titles or sending data over the network.
- Before running tests, review the [app tests](Tests/CommandTabTests), [packaging tests](Tools/PackageAppTests.swift) and [report checker](Tools/CheckTestReports.swift).

**Only build the copy you reviewed, and only if you trust it.** If anything looks suspicious, stop before compiling, running the app or granting access.

## Build and install

For a first install, use `make app` as shown below. If you already have a copy, [update it in place](#update-or-remove).

Build the app locally from source. It uses system frameworks and has no third-party dependencies. You do not need a paid Apple Developer membership.

The deployment target is macOS 14. Building requires a **Swift 6** toolchain. Install a compatible version of [Command Line Tools for Xcode](https://developer.apple.com/documentation/xcode/installing-the-command-line-tools/) or full Xcode. Toolchain availability depends on your macOS version. The build has been tested on Apple silicon.

1. If you need the developer tools, run `xcode-select --install` in Terminal and wait for the installation to finish. Check the toolchain with `swift --version`.
2. Type `cd ` in Terminal, including the trailing space, drag the extracted folder into Terminal and press Return. In the folder containing `Makefile`, run the following command.

   ```sh
   make app && open -R build/CommandTab.app
   ```

3. Finder selects the app. Move the entire `CommandTab.app` to a folder you plan to keep, such as Applications or your own tools folder. **Open it from its final location.** The app loads its resources from inside the bundle, so you can delete the source folder after moving the app out of it.
4. [Grant Accessibility access](#grant-accessibility-access) to CommandTab. Avoid running two switchers that both handle ⌘ Tab.

`make app` targets the local architecture, bundles the icon and translations, and verifies the signature. It uses ad hoc signing by default. You can also [choose a signing identity](#signing-with-a-certificate). `make app` does not launch the app or reset permissions.

### Grant Accessibility access

Starting with **0.5.5**, if CommandTab lacks access at launch, it tries to open **System Settings → Privacy & Security → Accessibility**. If it opens the wrong page, follow that path manually. Turn on CommandTab in the list.

A temporary card shows the running app’s version and path. An arrow points to System Settings when there’s room. Click **Show in Finder** to confirm the path. If the app is missing, click **+** in System Settings and select that `CommandTab.app`.

CommandTab checks the current process’s access with `AXIsProcessTrusted()` about every two seconds. The card closes when access is granted. If you click **Close**, checks continue and the card stays closed until the next launch.

If the switch is already on and the card stays open, see [Troubleshooting Accessibility after an update](#if-accessibility-still-fails-after-an-update).

### Open at login

Skip this section if you prefer to start CommandTab manually. The login guide appears only when you run `--login-guide` and uses the same card as the Accessibility guide. It requires **0.5.4 or later**. If you have 0.5.3, [update first](#update-or-remove).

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

## Controls

| Action | Result |
| --- | --- |
| Tap ⌘ Tab | Toggle between the two most recently used windows |
| Hold ⌘ and tap Tab | Step through the windows in recent-use order. Release ⌘ to switch |
| Hold ⌘ and Tab | Cycle faster over time. Release Tab to pause |
| Click a card | Switch immediately. Hovering preserves the keyboard selection |
| Quit from the menu bar | Return ⌘ Tab to macOS |

Menus and notices follow your Mac’s language preference for English or Chinese. App names and window titles appear in their original language.

The panel respects Reduce Motion. It lists windows on the current desktop of each display, skips hidden and minimized windows, and shows a short notice when the list is empty.

When CommandTab detects **Mission Control** or **Show Desktop**, it closes the panel and cancels any pending selection. Pressing ⌘ Tab in either view leaves windows in place and skips the empty desktop notice. Press ⌘ Tab again after leaving the view to resume switching. Completed switches stay in effect.

## Customize your build

### Menu bar icon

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

### Check the version

Use `--version` with a copy built from source that includes this command. **Older copies, including an earlier build 13, may ignore the flag and start the switcher.** If unsure, use `plutil` below.

```sh
/Applications/CommandTab.app/Contents/MacOS/CommandTab --version
```

This build prints `CommandTab 0.5.7 (build 14)` and exits. The result describes only the copy at the specified path. To see which copy is running, use `make locations` in the source folder.

To read the version and build number without launching the app, adjust the path as needed and run both commands.

```sh
plutil -extract CFBundleShortVersionString raw "/Applications/CommandTab.app/Contents/Info.plist"
plutil -extract CFBundleVersion raw "/Applications/CommandTab.app/Contents/Info.plist"
```

### Check status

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

### Timing and layout

If the panel briefly appears during quick taps, try changing `.milliseconds(110)` to `.milliseconds(180)` in [CommandTab.swift](Sources/CommandTab/CommandTab.swift). This delays the panel by another 70 ms. Releasing ⌘ still confirms the switch immediately.

| What to change | Where to look |
| --- | --- |
| How long to hold Tab before cycling starts, and how quickly it speeds up | `Session.press` and `Session.tick` in [HotKeys.swift](Sources/CommandTab/HotKeys.swift) |
| Card size and how many fit in a row | `cardSize` and `maxColumns` in [PanelLayout.swift](Sources/CommandTab/PanelLayout.swift) |
| Fade timing | `Fade.Direction.duration` in [SwitcherPanel.swift](Sources/CommandTab/SwitcherPanel.swift) |

Some [tests](Tests/CommandTabTests) check the original defaults. For the delay example, update the expected delay in [WindowStoreTests.swift](Tests/CommandTabTests/WindowStoreTests.swift) too. Review your changes, run `make test`, then [update your installed copy](#update-or-remove).

## Access and privacy

Accessibility is the only permission CommandTab needs. You can revoke it in System Settings at any time.

- The session event filter reads key codes on key-down and key-up to identify Tab. It checks modifiers and Tab repeats, passing other keys through. It does not extract typed characters or log keystrokes.
- Window matching uses Accessibility and system window metadata. To identify windows owned by [helper processes](Sources/CommandTab/WindowSource.swift), the app also checks parent process IDs and app bundle paths. The panel shows titles and icons. Recent window history holds up to 512 window identifiers in memory.
- The app does not capture screen contents, request Screen Recording or Input Monitoring, use the network, collect telemetry or install a login item.

## Update or remove

Download a fresh ZIP from **Code → Download ZIP**, extract it and [review the new source](#review-the-code-before-building). In Terminal, type `cd ` with a trailing space, drag in the **newly extracted folder** containing `Makefile` and press Return. Run this command before quitting CommandTab.

```sh
make locations
```

The guide shows the app version. Use `make locations` to distinguish builds. **0.5.6 (build 13)** simplified both guides. Build 12 introduced the extra process check before a permission reset.

Note the full path of the copy to update. The list includes versions and running status for apps directly inside `~/Applications` and `/Applications`, plus running copies elsewhere. For a stopped app in another folder, find its path in Finder.

**Quit the copy you’re updating and close its guide.** If the new build doesn’t meet the old app’s signing requirement, the update [resets Accessibility access](#when-an-update-resets-accessibility-access) for every copy with the same bundle ID in your account. In that case, quit **all** those copies and guides before updating.

Run one of the following commands from the new source folder. If `make locations` still finds just the intended copy after you quit, use the short form.

```sh
make update
```

To select a particular copy, set `APP`. For the shared Applications folder, use this command.

```sh
make update APP="/Applications/CommandTab.app"
```

For a custom folder, specify the path even if the app appeared in the list while running. Keep the quotes around paths with spaces.

```sh
make update APP="$HOME/Mac Tools/CommandTab.app"
```

You can also give a path relative to the source folder containing the Makefile. For example, if the source folder and `Mac Tools` are side by side, check the target first. Run the second command only if the path is correct.

```sh
make locations APP="../Mac Tools/CommandTab.app"
make update APP="../Mac Tools/CommandTab.app"
```

`make update` rebuilds and replaces the app in place. **It doesn’t launch the app.** After the update succeeds, reopen the app at the same path in Finder. If the updater reset access, [grant it again](#grant-accessibility-access). You don’t need to move the new app by hand.

An explicit path must point to an existing app in a writable folder. A wrong path stops the update. Without `APP`, `make update` stops if it finds multiple candidates. It falls back to an inactive `build/CommandTab.app` in the current source folder only if no other candidates are found.

`make update` signs and verifies the new app, skips identical bundles and refuses to replace a running copy or downgrade the version or same-version build number. It does not download code or quit the app.

Before replacing the app, the updater saves the old copy in **`.build/` inside the new source folder**. To keep the backup, move it elsewhere before deleting that folder.

### When an update resets Accessibility access

`make update` automatically checks whether the new app satisfies the installed app’s [designated requirement](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements), the signing rule macOS uses to recognize the same app across builds.

- If **the new app meets the requirement**, the updater keeps the existing record even if the version changes.
- If **the check confirms a mismatch**, the updater runs `/usr/bin/tccutil reset Accessibility local.commandtab.CommandTab` only after successfully replacing the app. You must grant access yourself when you reopen the app.
- If **the comparison fails with an error**, the update stops before replacement and leaves the record untouched.

When a signature mismatch calls for a reset, the updater also checks process names for your account. It does not read command-line arguments. If a process named `CommandTab` is present or the check is unavailable, the updater stops without resetting access. An unrelated process with that name can also block the reset. If replacement already succeeded, the error tells you the update is installed.

The reset affects only Accessibility for `local.commandtab.CommandTab` in your account, across **all copies**. Login items stay unchanged. Identical bundles, failed builds or replacements, `make app` and launching without access never trigger a reset.

Ad hoc signatures are tied to a specific build. Even rebuilding the same version in a different source folder can change the signature. If the updater kept the record, try ⌘ Tab before changing permissions.

### Signing with a certificate

Building locally with Command Line Tools requires neither the full Xcode app nor an Apple developer account. Sharing the source is free. A [free Apple Account](https://developer.apple.com/help/account/basics/about-your-developer-account/) can use a Personal Team in Xcode for local development. If Xcode creates a usable [Apple Development identity](https://developer.apple.com/help/account/certificates/certificates-overview/), you can reuse it below. Selecting Sign to Run Locally still uses ad hoc signing. Developer ID and notarization for distributing a finished app are separate.

If you already have an Apple Development identity, run `security find-identity -v -p codesigning` and pass the same identity's fingerprint as `SIGN_IDENTITY` to both `make app` and `make update`. Replace the example value below with the actual fingerprint.

```sh
make update APP="$HOME/Applications/CommandTab.app" SIGN_IDENTITY="YOUR_CERTIFICATE_FINGERPRINT"
```

A consistent signing identity can help macOS recognize updates. Changing identities may require approval again. The build stops if the identity is unavailable or if it would replace a certificate-signed app with an ad hoc build.

### If Accessibility still fails after an update

Use **Show in Finder** to check which copy is running. If the switch is on, wait a few seconds, then quit and reopen that copy. An earlier build can leave an entry with the same name. An update that already cleared the old record needs only your approval.

If the warning persists after you grant access, quit every CommandTab copy and close its guides. You can [reset just CommandTab’s Accessibility record](https://developer.apple.com/documentation/xcode/resetting-access-to-protected-resources-in-macos) in Terminal even if System Settings does not let you remove the entry.

```sh
tccutil reset Accessibility local.commandtab.CommandTab
```

This affects all copies sharing that bundle ID. Reopen the installed app and allow it in **Privacy & Security → Accessibility**. If it’s missing, click **+** and select that copy. The login item is independent. You don’t need to add it again.

### Remove CommandTab

Quit the app, remove its [login item](#open-at-login) if you added one, turn off its Accessibility access and move the app to the Trash.

## Compatibility and tests

Some windows may be missing or resist activation. System Settings and Passwords have been reported to appear in the list without coming to the front. Steam's main window has appeared in the list, but focus order for multiple helper-owned windows still needs verification. Full-screen windows, Spaces and multiple displays can behave differently across apps.

[Mission Control and Show Desktop detection](Sources/CommandTab/SystemOverview.swift) uses the owner, layer and bounds of system windows. These signals may vary with macOS versions, Stage Manager and display layouts. CommandTab checks them only during a switch or while a notice is visible. This requires no additional permissions.

Contributors can run `make test` in a logged-in graphical session. It covers switching, guide placement and status handling. Tests use invisible windows, simulated key events and system window metadata. They do not send keystrokes to other apps. The report checker compares both reports with the full list of compiled tests. Any skipped, failed or missing test fails the check. If a desktop test was skipped, run `make test` from Terminal while logged in to macOS. Run `make test-package` to check install paths, version comparisons and signature changes on temporary signed apps. The tests simulate guide launches and permission resets. Tests are optional for installation.

## License

Copyright © 2026 CommandTab contributors

CommandTab is licensed under the [GNU General Public License, version 3 only](LICENSE) (`GPL-3.0-only`). You may use, modify and redistribute it under that license. If you distribute a modified version, preserve the applicable notices, identify changes and dates, and follow the same license's corresponding source requirements. The software comes without warranty. See [LICENSE](LICENSE) for the full terms.
