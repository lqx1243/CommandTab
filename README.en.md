<img src="docs/app-icon.png" width="88" height="88" alt="Two overlapping windows">

# CommandTab

[简体中文](README.md)

Switch between individual windows on macOS with **⌘ Tab**. Two documents in one app, or two Finder windows, each get their own entry. Tap once to return to the previous window and again to switch back.

## Build and install

This project distributes source code. The build uses Swift and system frameworks, with no third-party dependencies or paid Apple Developer membership required.

The deployment target is macOS 14. Building requires a **Swift 6** toolchain. Install a compatible version of [Command Line Tools for Xcode](https://developer.apple.com/documentation/xcode/installing-the-command-line-tools/) or full Xcode. Toolchain availability depends on your macOS version. The build has been tested on Apple silicon.

1. Download **Source code (zip)** from a release and unzip it, or clone the repository.
2. If you need the developer tools, run `xcode-select --install` in Terminal and wait for the installation to finish. Check the toolchain with `swift --version`.
3. Type `cd ` in Terminal, including the trailing space, drag the extracted folder into Terminal and press Return. In the folder containing `Makefile`, run the following command.

   ```sh
   make app && open -R build/CommandTab.app
   ```

4. Finder selects the app. Drag it to Applications or `~/Applications` and **open it from its final location**.
5. Enable CommandTab under **System Settings → Privacy & Security → Accessibility**. The menu bar triangle changes to two overlapping windows when ready. Avoid running two switchers that both handle ⌘ Tab.

The build targets the local architecture, bundles the icon and translations, and applies and verifies an ad hoc signature. It does not launch the app, request access or reset permissions. No remote installer or changes to system security settings are needed to compile it.

## Controls

| Action | Result |
| --- | --- |
| Tap ⌘ Tab | Toggle between the two most recently used windows |
| Hold ⌘ and tap Tab | Step through the windows in recent-use order. Release ⌘ to switch |
| Hold ⌘ and Tab | Cycle faster over time. Release Tab to pause |
| Click a card | Switch immediately. Hovering preserves the keyboard selection |
| Quit from the menu bar | Return ⌘ Tab to macOS |

The panel shows app icons and window titles. It follows the system's Chinese or English language preference and respects Reduce Motion. It lists windows on the current desktop of each display, skips hidden and minimized windows, and shows a short notice when the list is empty.

## Access and privacy

CommandTab only requests Accessibility access. This is a broad permission. You can review the [keyboard filter](Sources/CommandTab/HotKeys.swift), [window handling](Sources/CommandTab/DesktopWindow.swift) and [build steps](Makefile) before building.

- The session event filter reads key codes on key-down and key-up to identify Tab. It checks modifiers and Tab repeats, passing other keys through. It does not extract typed characters or log keystrokes.
- Window matching uses Accessibility and system window metadata. The panel shows titles and icons. Recent window history holds up to 512 window identifiers in memory.
- The app does not capture screen contents, request Screen Recording or Input Monitoring, use the network, collect telemetry or install a login item.

## Update or remove

Quit CommandTab from the menu bar before updating. Build the new source and replace the app at the same location. A rebuild may change the local signature and require Accessibility access again. If the shortcut stops working, check that the permission refers to the current copy.

To uninstall, quit the app, turn off its Accessibility access and move the app to the Trash.

## Compatibility and tests

Some windows may be missing or resist activation. System Settings and Passwords have been reported to appear in the list without coming to the front. Steam's main window has appeared in the list, but focus order for multiple helper-owned windows still needs verification. Full-screen windows, Spaces and multiple displays can behave differently across apps.

Contributors can run `make test` in a logged-in graphical session. Tests use invisible windows in the test process, simulated key events and system window metadata. They do not send keystrokes to other apps. Tests are optional for installation.

## License

Copyright © 2026 CommandTab contributors

CommandTab is licensed under the [GNU General Public License, version 3 only](LICENSE) (`GPL-3.0-only`). You may use, modify and redistribute it under that license. If you distribute a modified version, preserve the applicable notices, identify changes and dates, and follow the same license's corresponding source requirements. The software comes without warranty. See [LICENSE](LICENSE) for the full terms.
