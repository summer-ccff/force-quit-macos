# Contributing

Thanks for helping improve **Force Quit**. Please read these guidelines before submitting a change.

## Before you start

1. Search existing issues to avoid duplicates.
2. Small bug fixes and focused improvements can be submitted directly as pull requests. For larger interaction or architecture changes, open an issue first.
3. Keep each pull request focused on one problem and describe reproduction steps, the change, and how you verified it.

## Development setup

- macOS 14 or later
- Xcode Command Line Tools (`xcrun swiftc`)
- No third-party dependencies or package manager required

```bash
git clone https://github.com/summer-ccff/force-quit-macos.git
cd force-quit-macos
make build
open "build/Force Quit.app"
```

## Code guidelines

- Keep zero third-party runtime dependencies; the interface uses SwiftUI and AppKit.
- Read system metrics through public macOS interfaces. Do not call `sudo` and do not add telemetry.
- Keep app termination on `terminate()`; do not bypass the normal unsaved-document flow.
- For a new metric, document its definition, refresh interval, permissions, and fallback when the hardware is unavailable.
- Preserve the native macOS visual language: SF fonts, SF Symbols, system neutral surfaces and semantic colors, compact hierarchy, and no decorative gradients or shadows.

## Before submitting

```bash
make build
make verify
```

For interaction changes, run the app and verify at least: quitting one app with its row `Quit` button, red close, yellow minimize, green zoom/restore, standard macOS menus and shortcuts, left-click on the menu bar icon, the right-click menu, search, expanding details, dragging, and restoring the window position after restart.

By submitting a pull request, you agree that your contribution is licensed under this repository's MIT License.
