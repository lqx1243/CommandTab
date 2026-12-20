# Update, troubleshoot or remove CommandTab

[CommandTab home](../README.md) · [简体中文](updating.zh-CN.md)

[Update](#update-in-place) · [Allow access](#grant-accessibility-access) · [Troubleshooting](#if-accessibility-still-fails-after-an-update) · [Signing](#signing-with-a-certificate) · [Remove](#remove-commandtab)

## Update in place

Download a fresh ZIP from **Code → Download ZIP**, extract it and [review the new source](development.md#review-the-source). In Terminal, type `cd ` with a trailing space, drag in the **newly extracted folder** containing `Makefile` and press Return. Run this command before quitting CommandTab.

```sh
make locations
```

Note the full path of the copy to update. The list includes versions and running status for apps directly inside `~/Applications` and `/Applications`, plus running copies elsewhere. For a stopped app in another folder, find its path in Finder.

**Quit the copy you’re updating and close its guide.** If the new build doesn’t meet the old app’s signing requirement, the update [resets Accessibility access](#when-an-update-resets-accessibility-access) for every copy with the same bundle ID in your account. In that case, quit **all** those copies and guides before updating.

Choose one of the commands below in the new source folder. If `make locations` still finds just the intended copy after you quit, use the short form.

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

If the updater reports `running unknown`, retry in Terminal while logged in to your Mac. The updater also rejects symbolic links, other apps and versions it cannot compare.

## Grant Accessibility access

Starting with **0.5.5**, if CommandTab lacks access at launch, it tries to open **System Settings → Privacy & Security → Accessibility**. If it opens the wrong page, follow that path manually. Turn on CommandTab in the list.

A temporary card shows the running app’s version and path. An arrow points to System Settings when there’s room. Click **Show in Finder** to confirm the path. If the app is missing, click **+** in System Settings and select that `CommandTab.app`.

CommandTab checks the current process’s access with `AXIsProcessTrusted()` about every two seconds. The card closes when access is granted. If you click **Close**, checks continue and the card stays closed until the next launch.

If the switch is already on and the card stays open, see [Troubleshooting Accessibility after an update](#if-accessibility-still-fails-after-an-update).

## If Accessibility still fails after an update

Use **Show in Finder** to check which copy is running. If the switch is on, wait a few seconds, then quit and reopen that copy. An earlier build can leave an entry with the same name. An update that already cleared the old record needs only your approval.

If the warning persists after you grant access, quit every CommandTab copy and close its guides. You can [reset just CommandTab’s Accessibility record](https://developer.apple.com/documentation/xcode/resetting-access-to-protected-resources-in-macos) in Terminal even if System Settings does not let you remove the entry.

```sh
tccutil reset Accessibility local.commandtab.CommandTab
```

This affects all copies sharing that bundle ID. Reopen the installed app and allow it in **Privacy & Security → Accessibility**. If it’s missing, click **+** and select that copy. The login item is independent. You don’t need to add it again.

## When an update resets Accessibility access

`make update` automatically checks whether the new app satisfies the installed app’s [designated requirement](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements), the signing rule macOS uses to recognize the same app across builds.

- If **the new app meets the requirement**, the updater keeps the existing record even if the version changes.
- If **the check confirms a mismatch**, the updater runs `/usr/bin/tccutil reset Accessibility local.commandtab.CommandTab` only after successfully replacing the app. You must grant access yourself when you reopen the app.
- If **the comparison fails with an error**, the update stops before replacement and leaves the record untouched.

When a signature mismatch calls for a reset, the updater also checks process names for your account. It does not read command-line arguments. If a process named `CommandTab` is present or the check is unavailable, the updater stops without resetting access. An unrelated process with that name can also block the reset. If replacement already succeeded, the error tells you the update is installed.

The reset affects only Accessibility for `local.commandtab.CommandTab` in your account, across **all copies**. Login items stay unchanged. Identical bundles, failed builds or replacements, `make app` and launching without access never trigger a reset.

Ad hoc signatures are tied to a specific build. Even rebuilding the same version in a different source folder can change the signature. If the updater kept the record, try ⌘ Tab before changing permissions.

## Signing with a certificate

Building locally with Command Line Tools requires neither the full Xcode app nor an Apple developer account. Sharing the source is free. A [free Apple Account](https://developer.apple.com/help/account/basics/about-your-developer-account/) can use a Personal Team in Xcode for local development. If Xcode creates a usable [Apple Development identity](https://developer.apple.com/help/account/certificates/certificates-overview/), you can reuse it below. Selecting Sign to Run Locally still uses ad hoc signing. Developer ID and notarization for distributing a finished app are separate.

If you already have an Apple Development identity, run `security find-identity -v -p codesigning` and pass the same identity's fingerprint as `SIGN_IDENTITY` to both `make app` and `make update`. Replace the example value below with the actual fingerprint.

```sh
make update APP="$HOME/Applications/CommandTab.app" SIGN_IDENTITY="YOUR_CERTIFICATE_FINGERPRINT"
```

A consistent signing identity can help macOS recognize updates. Changing identities may require approval again. The build stops if the identity is unavailable or if it would replace a certificate-signed app with an ad hoc build.

## Revoke access

Turn off CommandTab in **System Settings → Privacy & Security → Accessibility**. You can leave the disabled entry in the list.

## Remove CommandTab

Quit the app, remove its [login item](usage.md#open-at-login) if you added one, turn off its Accessibility access and move the app to the Trash.
