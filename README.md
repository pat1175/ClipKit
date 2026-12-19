<p align="center">
  <img src="docs/images/icon.png" width="128" height="128" alt="ClipKit icon">
</p>

<h1 align="center">ClipKit</h1>

<p align="center">
  <b>A lightweight, native macOS clipboard manager for text, images and files.</b><br>
  No accounts. No subscriptions. No unnecessary features.
</p>

<p align="center">
  <a href="https://github.com/pat1175/ClipKit/releases/latest"><img src="https://img.shields.io/github/v/release/pat1175/ClipKit?label=download&color=5b5bd6" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/macOS-27%2B-black?logo=apple" alt="macOS 27+">
  <img src="https://img.shields.io/badge/notarized-by%20Apple-2ea44f" alt="Notarized">
  <a href="LICENSE"><img src="https://img.shields.io/github/license/pat1175/ClipKit?color=blue" alt="MIT License"></a>
</p>

<p align="center">
  100 % native · Local-first · Offline · Open source · Zero telemetry
</p>

<p align="center">
  <img src="docs/images/menu.png" width="820" alt="ClipKit menu with an image preview on hover">
</p>

## Why ClipKit

The best clipboard managers are the ones you forget about: a paperclip in the menu bar, a native menu, one click to get something back. ClipKit keeps exactly that and adds what was missing: **images, screenshots and files**.

## Features

| You copy… | ClipKit shows… |
|---|---|
| 📝 Text | Its first line |
| 🔗 A link | The address |
| 🖼️ An image or screenshot | A thumbnail and its size; **hover for a large preview** |
| 📄 A file or document | Its Finder icon and name |
| 🗂️ Several files | An icon and how many |

- **One click** puts an entry back on the clipboard; `⌘0`–`⌘9` work while the menu is open.
- **No duplicates**: copying something again moves it back to the top.
- **Pinned clips** stay at the top and are never purged.
- **Plain text** on restore: no stray fonts or colors.
- **Files by reference**: a 500 MB PDF is not duplicated; renamed or moved files are still found.
- **Private by default**: content marked confidential by password managers is never recorded, and you can ignore any app.

## Settings

<table>
  <tr>
    <td align="center" width="33%"><img src="docs/images/settings-general.png" alt="General settings"><br><b>General</b><br>History size, storage limit, what to record, start at login, optional shortcut</td>
    <td align="center" width="33%"><img src="docs/images/settings-clips.png" alt="Clips Management"><br><b>Clips Management</b><br>Pin, delete, clear history, disk usage</td>
    <td align="center" width="33%"><img src="docs/images/settings-about.png" alt="About and updates"><br><b>About</b><br>Version and one-click updates</td>
  </tr>
</table>

**Ignored Apps** lists your applications: check the ones whose copies should never be recorded.

## Install

1. Download **ClipKit.zip** from the [latest release](https://github.com/pat1175/ClipKit/releases/latest).
2. Unzip it and drag **ClipKit.app** into **Applications**.
3. Open it and confirm. The paperclip appears in your menu bar.

ClipKit is signed and notarized by Apple. macOS may ask once whether ClipKit can read the clipboard: allow it, that is the whole point. You can change it later in System Settings › Privacy & Security.

New versions install from **Settings › About › Update**: ClipKit downloads the release, verifies its signature, replaces itself and relaunches.

## Privacy

Everything stays on your Mac, in `~/Library/Application Support/ClipKit` (a SQLite database and image files). No account, no analytics. The only network request is the daily update check against GitHub, which you can turn off in Settings › About.

## Build from source

Requires macOS 27 and Xcode 27. No third-party dependencies.

```sh
git clone https://github.com/pat1175/ClipKit.git
cd ClipKit
open ClipKit.xcodeproj   # then Run
```

<details>
<summary>Project layout</summary>

| Folder | Contents |
|---|---|
| `ClipKit/App` | App delegate, settings model, updater |
| `ClipKit/Capture` | Pasteboard polling, content detection, restore |
| `ClipKit/Storage` | SQLite history, image files |
| `ClipKit/Menu` | Status item menu, thumbnails, hover preview, global shortcut |
| `ClipKit/Preferences` | The four settings tabs (SwiftUI) |
| `scripts` | `make-icon.swift` (app icon), `release.sh` (signed, notarized GitHub release) |

</details>

<details>
<summary>Publishing a release</summary>

```sh
scripts/release.sh 1.1.0
```

Bumps the version, builds and signs with Developer ID, notarizes with the `ClipKit` notarytool keychain profile, tags, pushes and publishes the GitHub release with `ClipKit.zip`.

</details>

## License

[MIT](LICENSE)
