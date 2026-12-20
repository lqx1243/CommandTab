<img src="docs/app-icon.png" width="88" height="88" alt="Two overlapping windows">

# CommandTab

[简体中文](README.zh-CN.md) · [Terminal commands](docs/usage.md) · [Update or remove](docs/updating.md)

Use **⌘ Tab** to switch between individual windows on macOS. If you have two Finder windows open, you can jump straight from **Documents** to **Downloads**.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/switcher-en-dark.png">
  <img src="docs/switcher-en-light.png" width="764" alt="CommandTab shows two Finder windows, Documents and Downloads, and Meeting Notes.txt in TextEdit. Downloads is selected.">
</picture>

CommandTab is a lightweight menu bar app written in Swift and AppKit with AI assistance. It has no third-party dependencies or settings panel. The menu contains only **Quit CommandTab**.

## Controls

| Action | Result |
| --- | --- |
| Tap ⌘ Tab | Toggle between the two most recently used windows |
| Hold ⌘ and tap Tab | Step through windows. Release ⌘ to switch |
| Hold ⌘ and Tab | Cycle faster over time. Release Tab to pause |
| Click a card | Switch immediately. Hovering keeps the keyboard selection |
| Quit CommandTab | Restore the macOS app switcher |

The switcher skips hidden and minimized windows. It pauses in Mission Control and Show Desktop. Menus and notices follow your Mac’s English or Chinese language preference.

## Build and install

This repository distributes source code. You need macOS 14 or later and Swift 6 from [Command Line Tools for Xcode](https://developer.apple.com/documentation/xcode/installing-the-command-line-tools/) or Xcode. No paid developer account is required. Tested on Apple silicon.

> [!IMPORTANT]
> **Review the downloaded source before running any build or test command.** Check the [build scripts and app code](docs/development.md#review-the-source) for unexpected commands, keystroke logging or network activity. Only build and run a copy you trust.

CommandTab uses **Accessibility** to filter keyboard events for ⌘ Tab, identify windows and bring your selection forward. It does not log keystrokes, capture the screen, use the network or request Screen Recording or Input Monitoring access. [How it handles window data](docs/development.md#access-and-privacy)

1. Choose **Code → Download ZIP** and unzip it, or clone the repository. If needed, run `xcode-select --install` in Terminal. Check `swift --version`.
2. After reviewing the source, type `cd` followed by a space in Terminal. Drag in the folder containing `Makefile` and press Return. For a first install, run the following command.

   ```sh
   make app && open -R build/CommandTab.app
   ```

3. Move the selected app to Applications or another permanent folder. Open it there. Once the app is outside the source folder, you can delete the source.
4. Enable CommandTab in **System Settings → Privacy & Security → Accessibility**. If it’s missing, click **+** and select the installed app. The guide closes automatically. [Troubleshoot access](docs/updating.md#if-accessibility-still-fails-after-an-update)

Already installed? [Update in place](docs/updating.md) with `make update`. A signing change can require fresh Accessibility approval for all copies under your account.

## Guides

- [Show or hide the menu bar icon](docs/usage.md#menu-bar-icon), [open at login](docs/usage.md#open-at-login), or check [version](docs/usage.md#check-the-version) and [JSON status](docs/usage.md#check-status).
- [Update or remove CommandTab](docs/updating.md), choose a custom install path, or recover access.
- [Customize timing and layout in the source](docs/development.md#timing-and-layout) and [run tests](docs/development.md#tests).

## License

Copyright © 2026 CommandTab contributors

[GNU General Public License v3.0 only](LICENSE) (`GPL-3.0-only`).
