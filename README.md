<img src="docs/app-icon.png" width="88" height="88" alt="Two overlapping windows">

# CommandTab

[简体中文](README.zh-CN.md)

CommandTab is a lightweight macOS menu bar app. Use **⌘ Tab** to switch between individual windows, even within the same app.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/switcher-en-dark.png">
  <img src="docs/switcher-en-light.png" width="764" alt="CommandTab shows two Finder windows, Documents and Downloads, and Meeting Notes.txt in TextEdit. Downloads is selected.">
</picture>

Hold ⌘ and tap Tab to select a window. In this example, releasing ⌘ brings the **Downloads** window to the front.

There’s no settings window. Once switching is active, the menu contains only **Quit CommandTab**. You can [control the menu bar icon and its animation from Terminal](#menu-bar-icon), [check status as JSON](#check-status) or [customize the timing and layout in the source](#timing-and-layout).

CommandTab is written in Swift with AppKit. AI tools assisted with development.

## Review the code before building

Download the source from **Code → Download ZIP** on the repository page and unzip it, or clone the repository.

> [!IMPORTANT]
> **Review the exact source you downloaded before running any build or test command.** Build scripts can execute code on your Mac. Once you grant Accessibility access, CommandTab can filter keyboard events across apps and bring windows to the front.

- Check [Makefile](Makefile), the [packaging script](Tools/PackageApp.swift), the [optional login guide](Tools/LoginGuide.swift) and [Package.swift](Package.swift) for unexpected commands, downloads or dependencies.
- Inspect the [app source](Sources/CommandTab), especially the [keyboard filter](Sources/CommandTab/HotKeys.swift) and [window handling](Sources/CommandTab/DesktopWindow.swift). Look for malicious or unexpected behavior such as recording keystrokes, saving window titles or sending data over the network.
- If you plan to run the [app tests](Tests/CommandTabTests) or [packaging tests](Tools/PackageAppTests.swift), review those files too.

**Only build the copy you reviewed, and only if you trust it.** If anything looks suspicious, stop before compiling, running the app or granting access.

## Build and install

Build the app locally from source. It uses system frameworks and has no third-party dependencies. You do not need a paid Apple Developer membership.

The deployment target is macOS 14. Building requires a **Swift 6** toolchain. Install a compatible version of [Command Line Tools for Xcode](https://developer.apple.com/documentation/xcode/installing-the-command-line-tools/) or full Xcode. Toolchain availability depends on your macOS version. The build has been tested on Apple silicon.

1. If you need the developer tools, run `xcode-select --install` in Terminal and wait for the installation to finish. Check the toolchain with `swift --version`.
2. Type `cd ` in Terminal, including the trailing space, drag the extracted folder into Terminal and press Return. In the folder containing `Makefile`, run the following command.

   ```sh
   make app && open -R build/CommandTab.app
   ```

3. Finder selects the app. Drag it to Applications or `~/Applications` and **open it from its final location**.
4. Allow CommandTab under **System Settings → Privacy & Security → Accessibility**. If it’s missing, click **+** and select the installed app. Avoid running two switchers that both handle ⌘ Tab.

The build targets the local architecture, bundles the icon and translations, and verifies the signature. It uses ad hoc signing by default. You can also [choose a signing identity](#keeping-accessibility-access). Building does not launch the app or reset permissions.

### Open at login

Starting CommandTab manually works without any login item. To see the optional guide, run this command from the reviewed source directory after moving the app to its final location.

```sh
make login-guide
```

This opens Login Items in System Settings and shows the selected app’s version and path. The arrow points toward the settings window when there’s room. **Show in Finder** selects that copy. Close the guide to return to Terminal. It only runs on request and never checks or changes your login items.

If several copies are found, use `make locations` to compare them and specify the one you want with `make login-guide APP="/Applications/CommandTab.app"`.

To start CommandTab when you sign in, go to **System Settings → General → Login Items & Extensions → Open at Login**. Click **+** and select the installed `CommandTab.app`. On macOS 14 the pane is called **Login Items**. Select the entry and click **−** to remove it.

CommandTab never adds itself. This [macOS setting](https://support.apple.com/guide/mac-help/mh15189/mac) opens the main app after sign-in. It needs no separate background helper. If you move the app, check that the entry still points to the right copy.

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

### Check status

For scripts and agents, run the executable inside the app bundle directly. From the project folder after building **0.5.3 or later**, run the following command. If you moved the app, replace `./build/CommandTab.app` with its installed path.

```sh
./build/CommandTab.app/Contents/MacOS/CommandTab --status
```

The command prints one line of JSON and exits without starting the switcher or requesting Accessibility access.

```json
{"animateMenuBarIcon":true,"running":true,"showMenuBarIcon":true}
```

`running` indicates whether another CommandTab instance is running. If a sandbox hides the graphical session and no instance is found, the value is `null`. Scripts should treat that as unknown. It does not identify which copy is running or verify shortcut access. Run `make locations` to check the path and version.

The other fields report preferences, including defaults. A temporary menu, a warning or Reduce Motion can change what you actually see.

### Timing and layout

If the panel briefly appears during quick taps, try changing `.milliseconds(110)` to `.milliseconds(180)` in [CommandTab.swift](Sources/CommandTab/CommandTab.swift). This delays the panel by another 70 ms. Releasing ⌘ still confirms the switch immediately.

| What to change | Where to look |
| --- | --- |
| How long to hold Tab before cycling starts, and how quickly it speeds up | `Session.press` and `Session.tick` in [HotKeys.swift](Sources/CommandTab/HotKeys.swift) |
| Card size and how many fit in a row | `cardSize` and `maxColumns` in [PanelLayout.swift](Sources/CommandTab/PanelLayout.swift) |
| Fade timing | `Fade.Direction.duration` in [SwitcherPanel.swift](Sources/CommandTab/SwitcherPanel.swift) |

Some [tests](Tests/CommandTabTests) check the original defaults. For the delay example, update the expected delay in [WindowStoreTests.swift](Tests/CommandTabTests/WindowStoreTests.swift) too. Review your changes, run `make test`, then [rebuild and install](#build-and-install) your copy.

## Access and privacy

Accessibility is the only permission CommandTab requests. You can revoke it in System Settings at any time.

- The session event filter reads key codes on key-down and key-up to identify Tab. It checks modifiers and Tab repeats, passing other keys through. It does not extract typed characters or log keystrokes.
- Window matching uses Accessibility and system window metadata. To identify windows owned by [helper processes](Sources/CommandTab/WindowSource.swift), the app also checks parent process IDs and app bundle paths. The panel shows titles and icons. Recent window history holds up to 512 window identifiers in memory.
- The app does not capture screen contents, request Screen Recording or Input Monitoring, use the network, collect telemetry or install a login item.

## Update or remove

Download and [review the new source](#review-the-code-before-building). From that folder, list the copies, their versions and which one is running before you quit the one to update.

```sh
make locations
```

`make update` looks directly inside `~/Applications` and `/Applications` and includes running copies at other paths. If it finds multiple installations, it stops and lists them. An inactive `build/CommandTab.app` is a fallback only when there are no other candidates.

For multiple installations, subfolders or custom locations, pass the exact path. For example, to update only your personal copy, run the following command.

```sh
make update APP="$HOME/Applications/CommandTab.app"
```

For the shared Applications folder use `make update APP="/Applications/CommandTab.app"`. An explicit path must exist and never falls back to a different copy. The destination must be writable. After updating, open the same copy again.

`make update` builds locally, signs and verifies a temporary copy, then backs up the old app under `.build/` before swapping it in place. It skips identical bundles and refuses to replace a running app or downgrade its version or same-version build number. It never downloads code, quits the app or clears permissions.

### Keeping Accessibility access

**Try ⌘ Tab before changing any permissions.** If it works, you're done. If the menu shows a permission warning, check the installed copy in **Privacy & Security → Accessibility** and allow it again if needed.

macOS may [treat a different ad hoc build as a new app](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements). If you already have an Apple Development identity, run `security find-identity -v -p codesigning` and pass the same identity's fingerprint as `SIGN_IDENTITY` to both `make app` and `make update`. Replace the example value below with the actual fingerprint.

```sh
make update APP="$HOME/Applications/CommandTab.app" SIGN_IDENTITY="YOUR_CERTIFICATE_FINGERPRINT"
```

A consistent signing identity can help macOS recognize updates. Changing identities may require approval again. The build stops if the identity is unavailable or if it would replace a certificate-signed app with an ad hoc build.

### Remove CommandTab

Quit the app, remove its [login item](#open-at-login) if you added one, turn off its Accessibility access and move the app to the Trash.

## Compatibility and tests

Some windows may be missing or resist activation. System Settings and Passwords have been reported to appear in the list without coming to the front. Steam's main window has appeared in the list, but focus order for multiple helper-owned windows still needs verification. Full-screen windows, Spaces and multiple displays can behave differently across apps.

Contributors can run `make test` in a logged-in graphical session. Tests use invisible windows in the test process, simulated key events and system window metadata. They do not send keystrokes to other apps. Run `make test-package` to check installation selection and version comparisons on temporary fixtures, plus guide placement on simulated displays. Tests are optional for installation.

## License

Copyright © 2026 CommandTab contributors

CommandTab is licensed under the [GNU General Public License, version 3 only](LICENSE) (`GPL-3.0-only`). You may use, modify and redistribute it under that license. If you distribute a modified version, preserve the applicable notices, identify changes and dates, and follow the same license's corresponding source requirements. The software comes without warranty. See [LICENSE](LICENSE) for the full terms.
