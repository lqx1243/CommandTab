# Review, customize and test CommandTab

[CommandTab home](../README.md) · [简体中文](development.zh-CN.md)

[Review](#review-the-source) · [Privacy](#access-and-privacy) · [Timing and layout](#timing-and-layout) · [Tests](#tests)

## Review the source

> [!IMPORTANT]
> **Review the exact source you downloaded before running any build or test command.** Build scripts can execute code on your Mac. Once you grant Accessibility access, CommandTab can filter keyboard events across apps and bring windows to the front.

- Check [Makefile](../Makefile), the [packaging script](../Tools/PackageApp.swift) and [Package.swift](../Package.swift) for unexpected commands, downloads or dependencies.
- Inspect the [app source](../Sources/CommandTab), especially the [keyboard filter](../Sources/CommandTab/HotKeys.swift), [window handling](../Sources/CommandTab/DesktopWindow.swift) and [Accessibility and login guides](../Sources/CommandTab/SettingsGuide.swift). Look for malicious or unexpected behavior such as recording keystrokes, saving window titles or sending data over the network.
- Before running tests, review the [app tests](../Tests/CommandTabTests), [packaging tests](../Tools/PackageAppTests.swift) and [report checker](../Tools/CheckTestReports.swift).

**Only build the copy you reviewed, and only if you trust it.** If anything looks suspicious, stop before compiling, running the app or granting access.

## Access and privacy

Accessibility is the only permission CommandTab needs. You can revoke it in System Settings at any time.

- The session event filter reads key codes on key-down and key-up to identify Tab. It checks modifiers and Tab repeats, passing other keys through. It does not extract typed characters or log keystrokes.
- Window matching uses Accessibility and system window metadata. To identify windows owned by [helper processes](../Sources/CommandTab/WindowSource.swift), the app also checks parent process IDs and app bundle paths. The panel shows titles and icons. Recent window history holds up to 512 window identifiers in memory.
- The app does not capture screen contents, request Screen Recording or Input Monitoring, use the network, collect telemetry or install a login item.

## Build locally

`make app` targets the local architecture, bundles the icon and translations, and verifies the signature. It uses ad hoc signing by default. You can also [choose a signing identity](updating.md#signing-with-a-certificate). `make app` does not launch the app or reset permissions.

The build uses the local [SVG icon](../Resources/AppIcon.svg) and [translations](../Resources). For a separate build, specify a new destination such as `make app APP="build/Preview/CommandTab.app"`. Use [the update procedure](updating.md) for an installed app so the old copy is backed up.

## Timing and layout

If the panel briefly appears during quick taps, try changing `.milliseconds(110)` to `.milliseconds(180)` in [CommandTab.swift](../Sources/CommandTab/CommandTab.swift). This delays the panel by another 70 ms. Releasing ⌘ still confirms the switch immediately.

| What to change | Where to look |
| --- | --- |
| How long to hold Tab before cycling starts, and how quickly it speeds up | `Session.press` and `Session.tick` in [HotKeys.swift](../Sources/CommandTab/HotKeys.swift) |
| Card size and how many fit in a row | `cardSize` and `maxColumns` in [PanelLayout.swift](../Sources/CommandTab/PanelLayout.swift) |
| Fade timing | `Fade.Direction.duration` in [SwitcherPanel.swift](../Sources/CommandTab/SwitcherPanel.swift) |

Some [tests](../Tests/CommandTabTests) check the original defaults. For the delay example, update the expected delay in [WindowStoreTests.swift](../Tests/CommandTabTests/WindowStoreTests.swift) too. Review your changes, run `make test`, then [update your installed copy](updating.md).

## Tests

Tests are optional for installation. Review the test code first. Run both commands in the source folder from a logged-in macOS desktop.

```sh
make test
make test-package
```

`make test` checks switching, hot keys, guides, and panel behavior. It uses invisible windows, simulated key events and system window metadata. It does not send keystrokes to other apps. A separate focus test switches among three windows with the same title. The [report checker](../Tools/CheckTestReports.swift) rejects skipped, missing or failed tests. If a desktop test was skipped, run the tests from Terminal while logged in to macOS.

`make test-package` checks install paths, guide selection, version comparisons and signature changes on temporary signed apps. It simulates permission resets.

## License

CommandTab is licensed under the [GNU General Public License, version 3 only](../LICENSE) (`GPL-3.0-only`). You may use, modify and redistribute it under that license. If you distribute a modified version, preserve the applicable notices, identify changes and dates, and follow the same license's corresponding source requirements. The software comes without warranty. See [LICENSE](../LICENSE) for the full terms.
