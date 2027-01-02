# Changelog

This project follows [Semantic Versioning](https://semver.org/).

## [1.0.0] - 2026-12-31

First public release.

### Added

- Native macOS dark client interface using the system neutral palette, system blue, SF fonts, and SF Symbols.
- Real red, yellow, and green window controls: close to background, minimize, and zoom/restore.
- Standard macOS application, File, Edit, and Window menus with About, Hide, Quit, Close Window, editing, Minimize, Zoom, and Bring All to Front actions.
- A compact unified header with no repeated product title, brand icon, or duplicated running counts.
- One clean list row per app, with an explicit trailing `Quit` button for that app only.
- Left-click the menu bar icon to open the window; right-click for the utility menu.
- Global `⌃⌥Q` shortcut, launch at login, and background operation.
- Live storage, memory, uptime, and estimated electricity cost.
- Expandable status details for CPU, thermal state, memory/storage condition, network throughput, and battery when available.
- Search, draggable window, remembered position, native title bar, and a solid-color flat app icon.
- Re-entry guard: rapid duplicate events within 0.25 seconds are ignored so one gesture cannot remove multiple apps.

### Notes

- The prebuilt app targets macOS 14+ on Apple Silicon (arm64), is ad-hoc signed, and is not notarized by Apple.
- Electricity cost is an estimate based on an assumed average power draw and tariff. It is not a wall-power measurement.
