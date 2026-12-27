<div align="center">

<img src="assets/icon/tonkotsu-1024.png" width="128" alt="Tonkotsu icon">

# Tonkotsu

**Your month, served in the menu bar.**

A small, native calendar for the macOS menu bar. It's written in Swift and SwiftUI,
and it shows the events you already have in Calendar.

[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
![macOS 26+](https://img.shields.io/badge/macOS-26%2B-black)
![Swift 6.2](https://img.shields.io/badge/Swift-6.2-orange)

<img src="docs/screenshots/panel.png" alt="Tonkotsu: the month, the agenda and the details of an event" width="680">

</div>

## Why Tonkotsu

- **One click away.** The date sits in your menu bar. Click it to open your month and your next events, and click it again to close them.
- **Your calendars, as they are.** Tonkotsu reads the calendars you've set up in macOS, so there's no account to create and nothing to sync.
- **Join from the menu bar.** Click an event to see its details. If it has a meeting link, there's a **Join** button.
- **Private.** Tonkotsu makes no network requests of its own and has no telemetry.
- **At home on macOS 26.** Liquid Glass throughout, and no Dock icon.

## Features

### Your month and what's next

- A **month grid** with event dots in your calendars' colors. Turn on week numbers, shade the weekends, and start the week on Monday or Sunday.
- An **agenda** with the next days that have events, starting from the day you select.
- Drag sideways across the month to change it, or use the arrow keys.
- **Pin** the panel to keep it open while you work.

### Event details, one click away

Click an event to see its time, place, alerts, attendees and notes. Links from Google Meet, Zoom, Microsoft Teams, Webex and GoTo Meeting get a **Join** button.

> [!NOTE]
> Anyone can send you an invitation, so Tonkotsu doesn't trust its links. It only opens web links, and a link that isn't from a known meeting service says **Open** instead of **Join** and shows where it goes.

### Make it yours

<img src="docs/screenshots/settings-menu-bar.png" alt="Menu Bar settings with five date formats" width="49%"> <img src="docs/screenshots/settings-calendars.png" alt="Calendars settings" width="49%">

Choose one of five date formats for the menu bar, with or without the outline and the calendar icon. Choose which calendars to show, hide the dots or the agenda, and launch Tonkotsu at login.

## Keyboard shortcuts

These work while the panel is open.

| Action | Shortcut |
| --- | --- |
| Previous / next month | <kbd>←</kbd> / <kbd>→</kbd> |
| Previous / next week | <kbd>↑</kbd> / <kbd>↓</kbd> |
| Go to today | <kbd>R</kbd> |
| Open the selected day in Calendar | <kbd>↵</kbd> or double-click |
| Close the event details, then the panel | <kbd>esc</kbd> |
| Settings | <kbd>⌘</kbd><kbd>,</kbd> |
| Quit | <kbd>⌘</kbd><kbd>Q</kbd> |

## Getting started

> [!IMPORTANT]
> Tonkotsu needs macOS 26 (Tahoe) or later, on Apple Silicon.

### Download

Get the latest release from the [Releases page](https://github.com/reyzai/tonkotsu/releases/latest): download `Tonkotsu-<version>-arm64.dmg`, open it and drag **Tonkotsu** into **Applications**. Or install it with Homebrew:

```sh
brew trust --cask reyzai/tonkotsu/tonkotsu
brew install --cask reyzai/tonkotsu/tonkotsu
```

Homebrew asks you to trust casks that aren't in its own repository, and that's what the first line does.

Releases are signed with a Developer ID and notarized by Apple, so they open without Gatekeeper warnings. The first time you open Tonkotsu, macOS asks for access to your calendars. If you said no, you can change it in **System Settings ▸ Privacy & Security ▸ Calendars**.

### Updates

Tonkotsu doesn't update itself. With Homebrew, run `brew upgrade --cask tonkotsu`. Otherwise, download the new DMG from the [Releases page](https://github.com/reyzai/tonkotsu/releases).

### Build from source

You need Xcode 26 or later.

```sh
git clone https://github.com/reyzai/tonkotsu.git && cd tonkotsu
./build.sh                          # → build/Tonkotsu.app
open build/Tonkotsu.app
```

The code is in `Sources/Tonkotsu`. Start with `TonkotsuApp.swift` (the menu bar item), `PanelController.swift` (the window) and `PanelView.swift` (what's in it). The icon is `assets/icon/Tonkotsu.icon`; you can edit it with Icon Composer.

| Option | What it does |
| --- | --- |
| `--demo` or `TONKOTSU_DEMO=1` | Shows sample events |
| `--show-panel` | Opens the panel at launch |
| `--show-settings` | Opens Settings at launch |
| `TONKOTSU_DEBUG=1` | Logs the panel's position and size |

### Releasing (maintainers)

Set the version in `Resources/Info.plist`, then build the DMG:

```sh
SIGN_IDENTITY="Developer ID Application: …" NOTARY_PROFILE=… scripts/release.sh
```

The script signs, notarizes and staples both the app and the DMG, and prints the DMG's SHA-256. `NOTARY_PROFILE` is a keychain profile made by `xcrun notarytool store-credentials`. Then publish the DMG as a GitHub release tagged `v<version>`, and update the version and the SHA-256 in [homebrew-tonkotsu](https://github.com/reyzai/homebrew-tonkotsu).

### Try it with sample events

Demo mode shows made-up events and doesn't ask for calendar access. Quit Tonkotsu first if it's running:

```sh
open -a Tonkotsu --args --demo --show-panel
```

## Where your data lives

| What | Where |
| --- | --- |
| Events | In macOS Calendar. Tonkotsu reads them and doesn't keep a copy. |
| Settings | `~/Library/Preferences/ai.reyz.tonkotsu.plist` |

## Built with

SwiftUI and AppKit for the UI, and EventKit for the calendars. There are no third-party dependencies.

## License

[MIT](LICENSE)
