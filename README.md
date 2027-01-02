<p align="center">
  <img src="docs/icon.png" width="132" alt="Force Quit icon">
</p>

<h1 align="center">Force Quit for macOS</h1>

<p align="center">A native macOS desktop client for quitting apps one at a time while keeping an eye on your Mac.</p>

<p align="center">
  <a href="https://github.com/summer-ccff/force-quit-macos/releases/latest"><img src="https://img.shields.io/github/v/release/summer-ccff/force-quit-macos?display_name=tag&color=0A84FF" alt="GitHub release"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-20252A" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Swift-5-F05138?logo=swift&logoColor=white" alt="Swift 5">
  <a href="LICENSE"><img src="https://img.shields.io/github/license/summer-ccff/force-quit-macos?color=2EA44F" alt="MIT License"></a>
</p>

<p align="center">English</p>

![Force Quit main window](docs/screenshots/main.png)

## Highlights

- **Native macOS window:** real red, yellow, and green controls close the window to the background, minimize it, or zoom and restore it.
- **Standard macOS menus:** Force Quit, File, Edit, and Window menus provide About, Hide, Quit, Close Window, text editing, Minimize, Zoom, and Bring All to Front with standard shortcuts.
- **One app at a time:** each application occupies one clean row with an explicit trailing `Quit` button. No checklist and no separate submit step.
- **Respects the normal quit flow:** uses `NSRunningApplication.terminate()`, so apps can still show their unsaved-document prompts.
- **Live system sidebar:** storage, memory, uptime, and estimated electricity cost stay visible without repeating titles or counts.
- **More on demand:** CPU, thermal state, memory/storage conditions, network throughput, and battery when present.
- **Native and quiet:** Swift, SwiftUI, AppKit, no third-party runtime dependencies, no telemetry, no uploads.
- **macOS-native design:** SF fonts, SF Symbols, system neutral materials and semantic colors. Content uses solid fills, crisp borders, and compact spacing without decorative gradients or shadows.

## More status

![Expanded system status](docs/screenshots/more-status.png)

## Requirements

- macOS 14 Sonoma or later
- Prebuilt release: Apple Silicon (arm64)
- Building from source: Xcode or Xcode Command Line Tools

## Install

Download `ForceQuit-1.0.1-macOS-arm64.zip` from [Releases](https://github.com/summer-ccff/force-quit-macos/releases/latest):

```bash
unzip ForceQuit-1.0.1-macOS-arm64.zip -d ~/Downloads
mv ~/Downloads/"Force Quit.app" /Applications/
open "/Applications/Force Quit.app"
```

> [!NOTE]
> Public builds are ad-hoc signed and not notarized by Apple. Gatekeeper may warn about apps downloaded from the internet. After verifying the source, right-click the app and choose Open, or clear the quarantine attribute with `xattr -dr com.apple.quarantine "/Applications/Force Quit.app"`.

## Build from source

```bash
git clone https://github.com/summer-ccff/force-quit-macos.git
cd force-quit-macos
make build
open "build/Force Quit.app"
```

## Usage

- **Left-click** the menu bar power icon to open the window directly.
- **Right-click / Control-click** the icon for the background utility menu.
- Press **Control–Option–Q** to summon the window from any app.
- Click the trailing `Quit` button on an app row to quit only that app. The window stays open.
- The red window button hides the client to the background, yellow minimizes it, and green zooms to the available screen area or restores the previous size.
- Use standard macOS shortcuts such as `⌘W` to hide the window, `⌘M` to minimize, `⌘H` to hide the app, and `⌘Q` to quit the client completely.
- Search by app name, expand **More details**, or drag the window to reposition it.
- Press `esc` to hide the window; the helper keeps running.

## Measurements

| Metric | Source |
| --- | --- |
| Storage | `URLResourceValues` total and available capacity of the home volume |
| Memory | `host_statistics64`: active + wired + compressed pages |
| Uptime | Wall-clock interval from `kern.boottime`, including sleep |
| Estimated electricity | Uptime × assumed average power × tariff; default 15 W and ¥0.60/kWh |
| CPU | Delta of active/all ticks from `host_processor_info` |
| Thermal | Qualitative `ProcessInfo.thermalState`; not a temperature reading |
| Network | Byte deltas on physical `en*` interfaces from `getifaddrs` |
| Battery | IOKit Power Sources; hidden when no internal battery exists |

See [docs/METRICS.md](docs/METRICS.md) for formulas and limitations. Although the app is named **Force Quit**, it intentionally sends a normal quit request so unsaved work is not discarded silently.

## Privacy

No account, analytics SDK, crash reporting, or update network requests. System readings stay in memory on this Mac. Window position is the only persisted preference.

## Contributing

Issues and focused pull requests are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) first. Report security issues privately as described in [SECURITY.md](SECURITY.md).

## License

[MIT License](LICENSE) © 2026 summer-ccff

Repository presentation and open-source structure were informed by mature macOS projects such as [Stats](https://github.com/exelban/stats) and [Maccy](https://github.com/p0deje/Maccy). No source code from those projects is included here.
