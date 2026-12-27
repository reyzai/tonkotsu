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

- **Month grid** with event dots in your calendars' colors. You can turn on week numbers and start the week on Monday or Sunday.
- **Agenda** with the next days that have events, starting from the day you select.
- **Event details:** time, place, meeting link, alerts, attendees and notes.
- **Pin** the panel to keep it open while you work.
- **Choose what the menu bar shows:** five date formats, with or without the outline and the calendar icon.
- **Choose which calendars to show**, and whether to launch at login.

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

You can also drag sideways across the month to change it.

## Install

> [!IMPORTANT]
> Tonkotsu needs macOS 26 or later. The download is for Apple silicon.

With [Homebrew](https://brew.sh):

```sh
brew install --cask reyzai/tonkotsu/tonkotsu
```

Or download the DMG from the [latest release](https://github.com/reyzai/tonkotsu/releases/latest) and drag Tonkotsu to Applications. Both are signed and notarized. Update with `brew upgrade --cask tonkotsu`.

The first time you open it, macOS asks for access to your calendars. If you said no, you can change it in **System Settings ▸ Privacy & Security ▸ Calendars**.

### Build from source

You need Xcode 26 or later.

```sh
git clone https://github.com/reyzai/tonkotsu.git && cd tonkotsu
./build.sh                          # → build/Tonkotsu.app
cp -R build/Tonkotsu.app /Applications/
open /Applications/Tonkotsu.app
```

### Try it with sample events

Demo mode shows made-up events and doesn't ask for calendar access. Quit Tonkotsu first if it's running:

```sh
open -a Tonkotsu --args --demo --show-panel
```

## Development

| Option | What it does |
| --- | --- |
| `--demo` or `TONKOTSU_DEMO=1` | Shows sample events |
| `--show-panel` | Opens the panel at launch |
| `--show-settings` | Opens Settings at launch |
| `TONKOTSU_DEBUG=1` | Logs the panel's position and size |
| `SIGN_IDENTITY="…" ./build.sh` | Signs with your certificate instead of ad hoc |
| `scripts/release.sh` | Builds the signed and notarized DMG |

The code is in `Sources/Tonkotsu`. Start with `TonkotsuApp.swift` (the menu bar item), `PanelController.swift` (the window) and `PanelView.swift` (what's in it). The icon is `assets/icon/Tonkotsu.icon`; you can edit it with Icon Composer.

## License

[MIT](LICENSE)
