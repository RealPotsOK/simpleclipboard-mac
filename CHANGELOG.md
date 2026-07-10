# Changelog

All notable changes to Clipboard are documented in this file.

## [1.0.0] - 2026-07-10

### Added

- Native clipboard history panel positioned near the focused typing caret.
- Global `Command-Shift-V` history shortcut and configurable search behavior.
- Optional number-key quick paste with configurable modifiers.
- Item-count and age retention limits with optional history persistence.
- Clear, tinted, solid, and frosted-glass appearance modes.
- Configurable panel width, color, opacity, menu bar visibility, and launch at login.
- Sequential native paste fallbacks that stop after the first reported success.
- Electron text-field detection through macOS Accessibility APIs.
- Universal arm64 and x86_64 builds, release packaging, signing, and notarization tooling.

### Privacy

- Clipboard history remains local to the Mac.
- Pasteboard entries marked transient, concealed, or auto-generated are ignored.

