<p align="center">
  <img src="Resources/icon-preview.png" width="128" height="128" alt="CategoryMac icon">
</p>

<h1 align="center">CategoryMac</h1>

<p align="center">
  A Launchpad-style app launcher for macOS with your own folders.
</p>

<p align="center">
  <a href="https://github.com/AlexandrFedorenko/categoryMac/releases/latest"><img src="https://img.shields.io/github/v/release/AlexandrFedorenko/categoryMac" alt="Latest release"></a>
  <a href="https://github.com/AlexandrFedorenko/categoryMac/actions/workflows/ci.yml"><img src="https://github.com/AlexandrFedorenko/categoryMac/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-blue" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Swift-6-orange" alt="Swift 6">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="MIT License"></a>
</p>

---

macOS 26 replaced Launchpad with the Apps view in Spotlight, so you can no longer group
applications into folders. CategoryMac brings that back: every installed app in one grid,
with folders you arrange yourself, instant search, and a global shortcut.

It is a native SwiftUI app. It makes no network requests and needs no special permissions
(it asks to control Finder only when you delete an app you don't own, such as an App Store app).

## Features

- **All apps in one grid.** Finds apps in `/Applications`, `/System/Applications`,
  `~/Applications` and their subfolders, including iPhone and iPad apps on Apple silicon.
- **Folders.** Drop one app onto the middle of another to create a folder, drop apps onto a
  folder to add them, or drag them out to take them out again. Click a folder's name to rename it.
- **Your own order.** Drag an icon to the edge of another to place it there, in the main grid
  and inside folders. Folders can be moved too. **Sort Alphabetically** restores the default.
- **Automatic sorting.** One click sorts apps into folders by their App Store category.
- **Delete apps like in Finder.** Drag an icon onto the Trash in the Dock, or choose
  **Move to Trash** from its context menu (<kbd>⌘ ⌫</kbd> for the selected app).
  Apps that belong to macOS can't be deleted.
- **Search.** Start typing to filter by app name, category or folder name. The best match is
  selected, so Return opens it.
- **Keyboard navigation.** Arrow keys move the selection, Return opens the app or folder,
  Esc goes back.
- **Global shortcut.** <kbd>⌥ Space</kbd> by default; record any other combination in Settings.
- **A standard window.** Close, minimize, resize or go full screen. Size and position are
  remembered.
- **Speaks your language.** The interface follows the macOS language: English, Russian or
  Ukrainian.
- **Your choice of behavior.** Hide the window after launching an app (like Launchpad) or
  keep it open. Optionally hide it when you switch to another app. Optionally launch at login.

## Requirements

- macOS 14 Sonoma or later (designed for macOS 26 Tahoe)
- To build: Xcode 16 or later (Swift 6)

## Installation

### Download

1. Download the latest **CategoryMac-*.dmg** from
   [Releases](https://github.com/AlexandrFedorenko/categoryMac/releases/latest).
2. Open it and drag **CategoryMac** to **Applications**.
3. Open CategoryMac from Applications.

CategoryMac is not notarized by Apple yet, so macOS blocks it the first time you open it:

- **macOS 15 and later:** after the warning, open **System Settings › Privacy & Security**,
  scroll down and click **Open Anyway** next to CategoryMac, then confirm.
- **macOS 14:** right-click CategoryMac in Applications, choose **Open**, then **Open** again.

You only need to do this once. Each release also lists SHA-256 checksums of its files.

### Build from source

```bash
git clone https://github.com/AlexandrFedorenko/categoryMac.git
cd categoryMac
./build.sh install
```

This builds a universal (Apple silicon + Intel) `CategoryMac.app`, copies it to
`/Applications` and opens it. Run `./build.sh` without arguments to build into `build/` only.

To start CategoryMac automatically, turn on **Launch at Login** in Settings
(<kbd>⌘ ,</kbd>). Do this from the copy in `/Applications`.

## Usage

| Action | How |
| --- | --- |
| Show or hide the launcher | <kbd>⌥ Space</kbd> (configurable) or click the Dock icon |
| Search | Start typing |
| Move the selection | <kbd>←</kbd> <kbd>→</kbd> <kbd>↑</kbd> <kbd>↓</kbd> |
| Open the selected app or folder | <kbd>Return</kbd> |
| Go back: close folder, clear search, hide | <kbd>Esc</kbd> |
| Rearrange | Drag an icon to the left or right edge of another icon |
| Create a folder | Drag an app onto the middle of another app |
| Add to a folder | Drag an app onto the middle of a folder, or right-click › **Move to Folder** |
| Take out of a folder | Drag the app outside the open folder, or right-click › **Remove from Folder** |
| Rename a folder | Open it and click its name |
| Sort automatically | **⋯** › **Sort into Categories Automatically** |
| Restore alphabetical order | **⋯** › **Sort Alphabetically** |
| Settings | <kbd>⌘ ,</kbd> or **⋯** › **Settings…** |
| Minimize / full screen / close window | <kbd>⌘ M</kbd> / <kbd>⌃ ⌘ F</kbd> / <kbd>⌘ W</kbd> |

Closing the window keeps CategoryMac running, so the shortcut keeps working.
Quit it with <kbd>⌘ Q</kbd>.

## Settings

| Setting | Default |
| --- | --- |
| Launch at Login | Off |
| Hide Window After Opening an App | On |
| Hide Window When Switching to Another App | Off |
| Keyboard Shortcut | <kbd>⌥ Space</kbd>. Click it and press a new combination with ⌘, ⌥ or ⌃; clear it to turn the shortcut off. |

If another app already uses the shortcut you choose, Settings says so.

## Data and privacy

- Folders and the order of the grid are stored in `~/Library/Application Support/CategoryMac/layout.json`.
  If that file is ever unreadable, it is moved aside as `layout.unreadable-<timestamp>.json`
  instead of being overwritten, so nothing is lost.
- Preferences are stored in the standard user defaults
  (`io.github.alexandrfedorenko.categorymac`).
- Apps that you uninstall stay in their folder and reappear if you reinstall them.
- CategoryMac does not connect to the network and asks for no permissions: the global
  shortcut uses the Carbon hotkey API, which needs no Accessibility access.

## Project structure

```
Sources/CategoryMac/
├── App/      Entry point, app delegate, menu bar, global hotkey
├── Model/    App scanning, categories, layout and selection (LauncherStore), settings,
│             shortcuts, persistence, logging
└── Views/    SwiftUI views: grid, tiles, open folder, drag and drop, Settings window
Tests/CategoryMacTests/   Unit tests for the store, scanner, categories and storage
Resources/                Info.plist, app icon, translations (Localization/*.lproj)
scripts/make_icon.swift   Draws the icon at every size
build.sh                  Builds and signs the .app bundle
```

`LauncherStore` is the single source of truth. Views only read from it and call its methods,
and every change to the folders is saved right away. The store gets its storage, user
defaults and app scanner through its initializer, so tests run against temporary files and
fake app lists.

## Localization

Interface strings use their English text as the key and are translated in
`Resources/Localization/<language>.lproj/Localizable.strings`. To add a language, copy
`en.lproj` to a new folder (for example `de.lproj`), translate the values, and add the
language code to `CFBundleLocalizations` in `Resources/Info.plist`. A unit test fails if any
language is missing a key that English has.

## Development

```bash
swift build        # debug build
swift test         # run the unit tests
./build.sh         # build the .app bundle into build/
scripts/package.sh 1.0.0   # package build/CategoryMac.app as .dmg and .zip into dist/
open Package.swift # open in Xcode
```

To watch the logs:

```bash
log stream --predicate 'subsystem == "io.github.alexandrfedorenko.categorymac"'
```

## Releasing

Push a version tag. GitHub Actions runs the tests, builds the universal app, packages it and
publishes a release with the `.dmg`, `.zip` and checksums:

```bash
git tag v1.1.0
git push origin v1.1.0
```

## Known limitations

- Builds are signed ad hoc, not notarized, so macOS asks for confirmation the first time a
  downloaded copy is opened (see [Download](#download)). Notarization requires a paid Apple
  Developer account.

## License

[MIT](LICENSE) © 2026 Alexandr Fedorenko
