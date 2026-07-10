<p align="center">
  <img src="Resources/AppIcon.png" width="128" height="128" alt="Clipboard app icon">
</p>

# Clipboard

Clipboard is a native macOS clipboard-history app built with AppKit. It runs quietly in the background, opens beside the focused typing caret with `Command-Shift-V`, and pastes the selected history item back into the app you were using.

Clipboard supports macOS 13 Ventura and newer on Apple Silicon and Intel Macs.

## Features

- Text clipboard history with configurable item-count and age limits.
- Caret-aware placement in native, web, and Electron text fields.
- Optional "only appear when typing" behavior, enabled by default.
- Mouse selection and optional number-key quick paste.
- Search by double-pressing `Command-Shift-V` or using a dedicated shortcut.
- Clear, tinted, solid, and frosted-glass appearance modes.
- Configurable panel width, color, opacity, menu bar icon, and launch at login.
- Optional history persistence across restarts.
- Sequential native paste fallbacks that stop after the first reported success.
- Low-overhead pasteboard polling with an immediate refresh when the panel opens.

## Privacy

Clipboard has no network features. Copied text stays on the Mac and is stored in user defaults only when history persistence is enabled. Pasteboard entries marked transient, concealed, or auto-generated are ignored. Individual text entries are limited to 20,000 characters.

Development logs include short previews of copied text. Review and redact logs before sharing them.

## Install

Download a release archive, move `Clipboard.app` to `/Applications`, and open it. To build locally instead:

```sh
xcode-select --install
make verify
make install
```

The app registers itself as a login item after first launch. It can be disabled from the Clipboard menu bar menu or in macOS Login Items settings.

## Permissions

Accessibility permission is required to detect focused text fields and post the native `Command-V` event used for automatic paste.

1. Open System Settings > Privacy & Security > Accessibility.
2. Add and enable the exact `Clipboard.app` being run.
3. Quit and reopen Clipboard after changing the permission.

The optional System Events fallbacks can also request Automation permission. The normal native paste path does not require Automation when Accessibility is working.

For a stale development permission entry:

```sh
make reset-permissions
```

Then add `build/Clipboard.app` to Accessibility and restart the app.

## Use

- Copy text normally with `Command-C`.
- Press `Command-Shift-V` to open clipboard history.
- Double-press `Command-Shift-V` to search with the default configuration.
- Click an item or use its configured number shortcut to paste it.
- Press `Escape` or the `X` button to close the panel.
- Click the trash button once to arm it, then click the check mark to clear history.
- Open Settings from the menu bar icon to configure history, shortcuts, width, persistence, menu bar visibility, and appearance.

Selecting an item always makes it the current macOS clipboard value. If a target app blocks synthetic paste events, a normal `Command-V` will still paste the selected item.

## Development

Run the app with live logs:

```sh
make dev
```

Stop it with `Control-C`. The log is written to `build/clipboard-dev.log` and includes hotkey, caret-detection, history, and paste-method diagnostics.

Useful targets:

| Command | Purpose |
| --- | --- |
| `make build` | Build an ad-hoc signed universal app. |
| `make dev` | Launch the development app and tail logs. |
| `make test` | Run tests and verify the app bundle. |
| `make ci` | Clean, rebuild, test, and verify as CI does. |
| `make package` | Create an ad-hoc ZIP in `dist/`. |
| `make icon` | Regenerate the committed PNG and ICNS app icons. |
| `make signing-identities` | List code-signing identities in the keychain. |

Ad-hoc signatures are tied to one exact build, so macOS Accessibility permission is lost whenever source changes rebuild the app. For stable local development, copy `local.mk.example` to `local.mk` and set an Apple Development or trusted local code-signing identity:

```make
SIGN_IDENTITY := Apple Development: Your Name (TEAMID)
```

`local.mk` is ignored by Git. Keeping the same identity and bundle identifier allows macOS to recognize rebuilt versions as the same app.

## Release

Create a hardened-runtime release signed with a Developer ID Application certificate:

```sh
make release SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)"
```

The release archive is written to `dist/Clipboard-1.0.0-macOS.zip`.

To notarize, first store App Store Connect credentials in the keychain:

```sh
xcrun notarytool store-credentials clipboard-notary
make notarize \
  SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
  NOTARY_PROFILE="clipboard-notary"
```

The notarization target submits the ZIP, staples the accepted ticket to the app, validates it, and recreates the distributable archive.

## Contributing

Read [CONTRIBUTING.md](CONTRIBUTING.md) before opening a pull request. Security-sensitive reports should follow [SECURITY.md](SECURITY.md).

## License

Clipboard is available under the [MIT License](LICENSE).

