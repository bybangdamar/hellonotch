# Hello Notch — Changelog

All notable changes to **Hello Notch** are documented in this file.

---

## Unreleased (post-v1.0.6)

### Added
- **Scan to Send File (Local Wi-Fi Receive)** inside **Dropzone**:
  - Zero-dependency local HTTP receive server (`Network.framework` `NWListener`) with ephemeral port, fresh 24-byte `SecRandomCopyBytes` token, constant-time validation, streaming multipart uploads (`1 GiB`/file max + free disk check), strict filename sanitization, and automatic folder categorization under `~/Documents/Hello Notch/{image,document,music,video,other}/` (`0700`/`0600`).
  - Self-contained offline mobile web uploader featuring the inline **Hello Notch** icon, multi-file upload queue, real-time progress bars, and graceful **Session Ended** state.
  - 2-column Notch Receive UI with clickable **QR Code** (opens zoomed floating panel with caption, `Copy Link`, and `Esc` close), **`Active · Expires in Xm`** badge, **`Stop`** button, how-to description, and bordered **`Received Files`** list with horizontal empty state and `Reveal` action.
  - Collapsed notch live indicator (`qrcode` + `Live` / `Receiving` / count) clicking straight to **Dropzone → Receive**.
  - **Preferences → Dropzone → Scan to Send (Local Receive)** with `Auto-Stop Timeout` (`10 / 15 / 30 min`), `Save Location`, `Open in Finder`, and alert/sound toggles.
  - Fail-closed lifecycle: auto-stops on `Stop`, Sleep, Screen Sleep, Lock Screen, inactivity timeout, and quit.

### Improved
- **Check for Updates (About)**: Fixed `.accessory` app activation & notch modal lowering so Sparkle alerts always appear in front; added spinner (`Checking...`) and inline status (`You're up to date`, `Update available`, `Update check failed`); handled active `sessionInProgress` gracefully.
- **CPU & Memory Optimization**: Removed `Animatable` / `number ++` counting animations (`AnimatedDurationText`, `AnimatedHydrationCountdownText`, `AnimatedCountText`, `revealProgress`) from **Timers** (Pomodoro, Break, Timer) and **Hydration**.
- **Documentation**: Reorganized docs into `PRD.md`, `DESIGN.md`, `CHANGELOG.md`, `ENGINEERING.md`, `SECURITY.md`, and `RELEASE.md`, with a beginner-friendly unsigned DMG installation guide in `README.md`.

---

## v1.0.6 (Build 7) — 2026-12-29

- **Music & Media Controller**: Added `.music` right after `.hydration` by default using bundled `mediaremote-adapter` (zero new macOS permissions), Mini Notch indicator (artwork + equalizer bars), 3-line Full Notch layout with rotating vinyl disc (holds angle & full size on pause), interactive seek bar, and global `musicGlowColor` styling.
- **Opt-in Synced Lyrics & Fullscreen Sing Mode**: Added `LyricsService` (LRCLIB, `TrackMetadataNormalizer`, unified SHA-256 key, `LyricsCache/` `0700`/`0600`), inline lyrics preview, `With Lyrics / Without Lyrics` spring toggle, 40/60 split layout, Reload Lyrics button, and capsule dropdowns for Font Size (5 presets), Sync (`-1.25s..+1.25s`), and Speed (`0.75×..1.25×`).
- **HD Artwork Fallback**: Added opt-in iTunes Search `600×600` artwork fallback (`musicHDArtworkEnabled = false` default, `NSCache` capped at 12 items / 6 MB).
- **Preferences & Navigation**: Moved **License** into **About** as a modal sheet with `×` close button and removed duplicate Font Size slider from Preferences → Music.
- **Deployment**: Universal Binary (`arm64` + `x86_64`), Hardened Runtime, updated Sparkle 2 EdDSA signature.

---

## v1.0.4 & Architecture / Security Re-Engineering

- **Unified Theme & Liquid Glass**: Separated **Liquid Glass** toggle with 5-step **Glass Tint** (`20%–100%`) and **Dark / Light / Auto** themes rendered deterministically via `NotchLiquidGlassSurface` across minimized, preview, and full notch states.
- **Notch Style & Height Polish**: Visual thumbnail cards (`Capsule`, `Micro`, `Classic`), fixed horizontal swell, pill-shaped minimized `Capsule`, and `-4px`–`0px` `Notch Height` slider.
- **Display Support**: Added **Display Mode** (`All Displays`, `Follow Cursor` via zero-wakeup `NSTrackingArea` sensors, and `Primary Display Only`).
- **Work Mode, Lunch Break & Eye Rest (Timers)**: Scheduled Work Mode (`Start`/`End` + `Mon–Sun`), 30m-step Lunch Break, and Eye Rest reminders with sleep/lock/wake safety reset.
- **Zero-Wakeup Hover Sensor & Two-Phase Backing Store**: Native `NSTrackingArea` hover sensor panel and compact idle `NotchPanel` backing store.
- **Event-Driven Scheduling & Memory Optimization**: Single precision `DispatchWorkItem` wakeups for Hydration & Prayer Times, on-demand `indonesia_cities.json` (514 cities / 34 provinces), `ImageIO` thumbnail downsampling (`480px`), `NSHostingView` teardown on close.
- **Security Hardening**: POSIX `"--"` + symlink validation for `/usr/bin/zip`, `0700`/`0600` local storage permissions, pasteboard bounds (`256 KB` text / `48 MB` image), and BiDi/control-char URL filtering.
- **Custom Notification Sound & Lifecycle**: Bundled `notif.mp3`, 5-second auto-hold when opening from menu bar, auto-hide on shutdown/sleep.

---

## v1.0.2

- Added `Obsidian Capsule`, `Stealth Micro`, and `Cupertino Classic` notch styles with 5-second live preview.
- Added background-only `Show in Notch Bar` toggle with `"Hidden"` badges in **Menu Order**.
- Reorganized Preferences hierarchy, unified Launch at Login card, custom `MenuBarIcon`, and centered Pop-Out windows.
- Removed Bluetooth battery polling and tightened memory/storage cleanup.

---

## v1.0.1

- Added `Light` theme & adaptive contrast (`NotchAccentPalette`), global **Glow System** (5 styles, 11 presets, `Maximum Glow Time`), **Hydration Deep Ocean Parallax**, **Prayer Times** bell curve, and multi-file clipboard splitting.
- Added Hello Intro glow + 3-second menu peek, Teleprompter reading lock, and AirDrop empty state matching Shelf.

---

## v1.0.0

- Initial release with 9 modular tools: **Dropzone** (Shelf, AirDrop, `.zip`, Quick Look, Auto-Clean), **Clipboard** (JSON Prettify, Apple Vision OCR/QR), **Timers** (Pomodoro, Timer, Stopwatch), **Prayer Times** (offline astronomical calc), **Hydration**, **Teleprompter**, **Mirror**, **Caffeine**, and **Battery**.
