# Contributing

Contributions are welcome. Keep changes focused, preserve the native AppKit design, and avoid adding dependencies unless they remove substantial complexity.

## Setup

Clipboard requires macOS 13 or newer and the Xcode Command Line Tools.

```sh
xcode-select --install
make ci
```

Run the development app with live logs:

```sh
make dev
```

Development logs can contain previews of copied text. Redact private content before attaching logs to an issue or pull request.

## Pull Requests

Before opening a pull request:

1. Run `make ci`.
2. Test `Command-Shift-V` in native and Electron text fields.
3. Confirm mouse selection and number-key selection paste exactly once.
4. Test Escape, search, clear confirmation, and changed-setting reset buttons.
5. Confirm launch at login and persisted-history behavior when those areas change.
6. Update `CHANGELOG.md` for user-visible changes.

Do not commit `build/`, `dist/`, development logs, signing certificates, notarization credentials, or copied user data.

