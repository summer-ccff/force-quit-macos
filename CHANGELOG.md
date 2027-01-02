# Changelog

This project follows [Semantic Versioning](https://semver.org/).

## [1.0.1] - 2027-01-02

Native Dark client update.

### Changed

- Replaced the menu-bar utility layout with a native macOS dark desktop client.
- Added real red, yellow, and green window controls: close to background, minimize, and zoom/restore.
- Added a compact unified header without duplicated product titles, brand blocks, or running counts.
- Redesigned the Applications area as clean rows containing icon, app name, PID, and an explicit trailing `Quit` button.
- Adopted macOS system neutral surfaces, system blue, system red, SF fonts, and SF Symbols.
- Added standard Force Quit, File, Edit, and Window menus with About, Hide, Quit, Close Window, editing, Minimize, Zoom, and Bring All to Front actions.
- Preserved normal quit semantics, the 0.25-second re-entry guard, live metrics, search, window position memory, menu-bar icon, and global shortcut.

## [1.0.0] - 2026-12-31

First public release.

### Added

- Flat Amber menu-bar interface with deep coffee surfaces, warm gold accents, and a two-column app board.
- An independent `×` button on every app icon for sending a quit request directly to that app.
- Left-click the menu bar icon to open the window; right-click for the utility menu.
- Global `⌃⌥Q` shortcut, launch at login, and background operation.
- Live storage, memory, uptime, and estimated electricity cost.
- Expandable status details for CPU, thermal state, memory/storage condition, network throughput, and battery when available.
- Search, draggable window, remembered position, and a solid-color flat app icon.
- Re-entry guard: rapid duplicate events within 0.25 seconds are ignored so one gesture cannot remove multiple apps.

### Notes

- The prebuilt app targets macOS 14+ on Apple Silicon (arm64), is ad-hoc signed, and is not notarized by Apple.
- Electricity cost is an estimate based on an assumed average power draw and tariff. It is not a wall-power measurement.
