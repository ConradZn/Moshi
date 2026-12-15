<div align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="assets/icon-macos-dark.png?v=15" /><img src="assets/icon-macos-light.png?v=15" width="128" height="128" alt="Moshi Icon" /></picture>
  <h1>Moshi</h1>
  <p><strong>A lightweight, native macOS floating Applications launcher inspired by macOS 27's compact window style.</strong></p>

  <p>
    <a href="https://conradzn.github.io/Moshi/"><img src="https://img.shields.io/badge/Website-Live%20Page-4BA8FF?style=flat-square" alt="Website"></a>
    <a href="https://github.com/ConradZn/Moshi/releases/latest"><img src="https://img.shields.io/badge/Download-v1.0.0-F5F7FC?style=flat-square" alt="Download"></a>
    <img src="https://img.shields.io/badge/macOS-13%E2%80%9326-39D98A?style=flat-square" alt="macOS">
    <img src="https://img.shields.io/badge/Swift-Pure%20Native-F0923E?style=flat-square" alt="Swift">
    <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-9CA6BA?style=flat-square" alt="MIT License"></a>
  </p>
</div>

---

## Preview

| Dark Mode | Light Mode |
| :---: | :---: |
| ![Moshi Dark Mode](docs/screenshots/dark.png?v=21) | ![Moshi Light Mode](docs/screenshots/light.png?v=21) |

## Features

- **Automatic Light & Dark Mode** — Seamlessly matches your macOS system appearance with refined translucent glass vibrancy.
- **Native Launchpad Behavior** — Runs silently as an `LSUIElement` accessory app: no menu bar clutter and no running dot under the Dock icon. Click the Dock icon once to open, click again to close.
- **60 FPS Scrolling & Pre-rendered Icons** — Pre-flattens multi-representation `.icns` assets on a background queue and separates the window shadow layer for silky-smooth scrolling even on Intel integrated graphics.
- **DPI-Aware Scaling** — Automatically scales window proportions, icon size, and typography for both LoDPI (1x) and Retina HiDPI (2x) displays.
- **Instant Search & Categories** — Filter by Social, Creativity, Productivity & Finance, Utilities, or Other, switch between Grid and List view, or press `⌥ Space` anywhere without Accessibility permissions.
- **Zero Dependencies** — Pure SwiftUI + AppKit + Carbon hotkey (~1 MB standalone binary, zero Electron, SIP-safe).

## Installation

1. Download **`Moshi-v1.0.dmg`** from [GitHub Releases](https://github.com/ConradZn/Moshi/releases/latest).
2. Drag **`Moshi.app`** into **`/Applications`** and pin it to your Dock.
3. Click **`Moshi`** in the Dock (or press **`⌥ Space`**) to launch.

### Build from Source

```bash
git clone https://github.com/ConradZn/Moshi.git
cd Moshi
./build_app.sh
cp -R build/Moshi.app /Applications/
```

## License

MIT © [ConradZn](https://github.com/ConradZn)
