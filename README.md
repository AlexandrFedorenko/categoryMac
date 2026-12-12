<p align="center">
  <img src="Resources/icon-preview.png" width="128" height="128" alt="CategoryMac icon">
</p>

<h1 align="center">CategoryMac</h1>

<p align="center">
  A Launchpad-style app launcher for macOS with your own folders.
  <br>
  <a href="README.ru.md">Русская версия</a>
</p>

<p align="center">
  <a href="https://github.com/AlexandrFedorenko/categoryMac/actions/workflows/ci.yml"><img src="https://github.com/AlexandrFedorenko/categoryMac/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-blue" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Swift-6-orange" alt="Swift 6">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="MIT License"></a>
</p>

---

macOS 26 replaced Launchpad with the Apps view in Spotlight, so you can no longer group
applications into folders. CategoryMac brings that back: every installed app in one grid,
with folders you arrange yourself, instant search, and a global shortcut.

It is a native SwiftUI app. It needs no special permissions and makes no network requests.

## Features

- **All apps in one grid.** Finds apps in `/Applications`, `/System/Applications`,
  `~/Applications` and their subfolders, including iPhone and iPad apps on Apple silicon.
- **Folders.** Drop one app onto another to create a folder, drop apps onto a folder to add
  them, or drag them out to take them out again. Click a folder's name to rename it.
- **Automatic sorting.** One click sorts apps into folders by their App Store category.
- **Search.** Start typing to filter by app name, category or folder name. Press Return to
  open the first result.
- **Global shortcut.** <kbd>⌥ Space</kbd> shows or hides the launcher from anywhere.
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

There is no notarized release yet, so build it from source:

```bash
git clone https://github.com/AlexandrFedorenko/categoryMac.git
cd categoryMac
./build.sh install
```

This builds a universal (Apple silicon + Intel) `CategoryMac.app`, copies it to
`/Applications` and opens it. Run `./build.sh` without arguments to build into `build/` only.

To start CategoryMac automatically, turn on **Launch at Login** in the **⋯** menu.
Do this from the copy in `/Applications`.

## Usage

| Action | How |
| --- | --- |
| Show or hide the launcher | <kbd>⌥ Space</kbd> or click the Dock icon |
| Search | Start typing |
| Open the first search result | <kbd>Return</kbd> |
| Go back: close folder, clear search, hide | <kbd>Esc</kbd> |
| Create a folder | Drag an app onto another app |
| Add to a folder | Drag an app onto a folder, or right-click › **Move to Folder** |
| Take out of a folder | Drag the app outside the open folder, or right-click › **Remove from Folder** |
| Rename a folder | Open it and click its name |
| Sort automatically | **⋯** › **Sort into Categories Automatically** |
| Minimize / full screen / close window | <kbd>⌘ M</kbd> / <kbd>⌃ ⌘ F</kbd> / <kbd>⌘ W</kbd> |

Closing the window keeps CategoryMac running, so the shortcut keeps working.
Quit it with <kbd>⌘ Q</kbd>.

## Data and privacy

- Folders are stored in `~/Library/Application Support/CategoryMac/layout.json`.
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
├── Model/    App scanning, categories, folder logic (LauncherStore), persistence, logging
└── Views/    SwiftUI views: grid, app and folder tiles, open folder, icon cache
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
open Package.swift # open in Xcode
```

To watch the logs:

```bash
log stream --predicate 'subsystem == "io.github.alexandrfedorenko.categorymac"'
```

## Known limitations

- Apps inside the grid and inside folders are sorted alphabetically. Manual ordering is not
  supported yet.
- The shortcut is fixed to <kbd>⌥ Space</kbd>. If another app already uses it, CategoryMac
  logs a warning and you can still open it from the Dock.
- Builds are signed ad hoc, not notarized. A copy downloaded from the internet (for example,
  from a CI artifact) has to be opened once with right-click › **Open**.

## License

[MIT](LICENSE) © 2026 Alexandr Fedorenko
