# Hello Notch — Product Requirements Document (PRD)

- **Product Name**: Hello Notch
- **Current Version**: `1.0.6` (build `7`)
- **Last Updated**: `2026-12-29`
- **Bundle Identifier**: `id.hello.notch`
- **Platform**: macOS `15.6+` (Apple Silicon `arm64` & Intel `x86_64`)
- **Repository**: [github.com/bybangdamar/hellonotch](https://github.com/bybangdamar/hellonotch)
- **Maintainer**: `@bybangdamar`

---

## 1. Product Vision & Purpose

Hello Notch transforms the MacBook camera notch into a sleek, lightweight, and customizable productivity hub. It consolidates everyday micro-tools — file staging, clipboard history, timers, offline prayer times, hydration reminders, teleprompter scripts, an on-demand mirror, keep-awake caffeine control, and battery analytics — right at the top edge of the screen without cluttering the dock, desktop, or menu bar.

---

## 2. Target Audience

- MacBook users (especially with hardware notches) who want instant, keyboard- and cursor-accessible utilities.
- Remote workers, students, developers, and content creators needing timers, a teleprompter, quick file sharing, and clipboard history.
- Privacy-conscious users who prefer offline-first apps with zero telemetry and minimal CPU/RAM footprint.
- Muslim users in Indonesia and globally who need accurate, offline prayer schedules without granting Location permissions.

---

## 3. Core Goals & Non-Goals

### Goals
1. **Low Overhead**: Near-zero idle CPU usage; pause redraws/timers when collapsed where possible; event-driven battery monitoring via `IOKit.ps`.
2. **Offline-First & Private**: Zero telemetry, zero analytics, zero cloud accounts, zero Location Services permission.
3. **Customizable Experience**: Custom Left/Right module order (max 5 per side), animation presets, skin modes, glow color presets, and collapsed indicator behavior.
4. **Native Feel**: Smooth integration with the physical notch, native macOS `.alert` confirmations, native segmented pickers, and optional Sparkle 2 updates from GitHub Releases.

### Non-Goals
- No third-party analytics, ads, or subscription/login flows.
- No Location Services / GPS tracking.
- No system-wide Accessibility event tapping or invasive window hooks (the earlier optional `Controls` module was intentionally removed).
- No always-on background camera access.

---

## 4. Functional Requirements

### 4.1 Notch Shell & Navigation
- **FR-1.1**: Expand/collapse via hover (configurable delay & `Cursor Outside to Close`), click outside (`Click Outside to Close`), or optional swipe gesture (default OFF).
- **FR-1.2**: Split navigation bar aligned around the physical notch cutout with default order:
  - **Left (5)**: `Dropzone`, `Clipboard`, `Timers`, `Prayer Times`, `Hydration`
  - **Right (5 + pinned Settings)**: `Music`, `Teleprompter`, `Mirror`, `Caffeine`, `Battery`, `Settings`
- **FR-1.3**: Cross-side drag-and-drop reordering in **Preferences → Menu Order** (max 5 items per side; `Settings` pinned right).
- **FR-1.4**: Reset active tab to `defaultModule` (`Dropzone` by default) upon collapsing.
- **FR-1.5**: Compact collapsed indicator showing **icon only on the left** and **detail value on the right** with dynamic auto-width matching real physical notch height.
- **FR-1.6**: Configurable `Notch Style` (`Capsule` / `Micro` / `Classic` visual thumbnail cards), `Theme` (`Dark` / `Light` / `Auto`), independent `Liquid Glass` toggle with 5-step `Glass Tint` (`20%–100%`) applied consistently across minimized, preview, and full states, 5-step `Notch Height` slider (`-4px` to `0px`, default `0px`, previewing single-row module bar only), `Display Mode` (`All Displays` / `Follow Cursor` / `Primary Display Only`), `Open Animation` (5 presets + 10-step duration), global `Glow Effects` (5 styles + 11 color presets + `Maximum Glow Time`), `Show Border`, and `Show Shadow Glow`.
- **FR-1.7**: Background-only mode (`Show in Notch Bar`) for **Prayer Times**, **Hydration**, **Battery**, and **Clipboard** so alerts/reminders/history keep running while hidden from the notch bar.
- **FR-1.8**: Clicking **Open Hello Notch** from the menu bar opens the notch and holds it open for **5 seconds** even when the cursor is outside (hands off immediately on hover-in). Auto-hides upward on Lock Screen, Sleep, and Shutdown (`willPowerOffNotification`).

### 4.2 Module Requirements (10 Total Modules)

#### 1. Dropzone (Shelf & AirDrop)
- **FR-2.1**: Always-enabled module for dragging and staging local files (Copy or Move mode).
- **FR-2.2**: One-click AirDrop sharing for staged items or direct drops (configurable folder support).
- **FR-2.3**: Reliable hover remove button (`×`) on staged item tiles and optional file count badge.
- **FR-2.4**: Optional auto-reset transfer mode when shelf becomes empty.

#### 2. Clipboard
- **FR-2.5**: Local `NSPasteboard` history stored on disk (`~/Library/Application Support/Hello Notch/` with one-time legacy migration from `NotchSpace/`).
- **FR-2.6**: Category filters (`All`, `Text`, `Link`, `Image`, `Doc`), List/Grid view toggle, and configurable retention limit (`10–50` items) with native macOS confirmation when reducing limit or clearing history.

#### 3. Timers
- **FR-2.7**: Three modes via native segmented picker: **Pomodoro**, **Timer**, and **Stopwatch**.
- **FR-2.8**: **Pomodoro**: Work/Break cycles, quick presets (`25m`, `30m`, `45m`, `60m`), custom duration (`1–999m`, 3-digit input box), Start/Pause/Stop/Reset, break reminder banner, optional **Work Mode** active schedule (Start/End hours, Mon–Sun days), optional **Lunch Break** window (5 options in 30m steps for Start `11:00–13:00` and End `12:00–14:00` with live duration calculation), and **Eye Rest** reminders (interval `15m–60m`, duration `10s–30s`, centralized alerts/glow, auto-pause on Lunch Break / Break / sleep / lock).
- **FR-2.9**: **Timer**: Quick presets (`1m`, `5m`, `10m`, `15m`), custom `MMM:SS` input (max 3-digit minutes), millisecond display shown only after starting, Start/Pause/Resume/Stop/Reset, completion glow + notification + sound.
- **FR-2.10**: **Stopwatch**: Low-CPU elapsed time calculation (`Date().timeIntervalSince(...)`), millisecond display shown only after starting, horizontal scrollable lap list, Start/Pause/Resume/Lap/Stop/Reset.
- **FR-2.11**: Independent glow color presets for Pomodoro, Timer, and Stopwatch; optional collapsed countdown indicator.

#### 4. Prayer Times
- **FR-2.12**: 100% offline astronomical prayer calculation in pure Swift (`Fajr`, `Sunrise`, `Dhuhr`, `Asr`, `Maghrib`, `Isha`).
- **FR-2.13**: Selectable calculation methods with description: `Kemenag RI`, `MWL`, `ISNA`, and `Umm al-Qura`.
- **FR-2.14**: Searchable offline city picker backed by bundled `indonesia_cities.json` (514 Kota/Kabupaten across 34 provinces, grouped with pinned uppercase province headers) plus optional manual Latitude/Longitude fallback.
- **FR-2.15**: Two-column UI featuring live `HH:mm:ss left` countdown, progress bar, city/method labels, and time-proportional curved solar arc (`Fajr → Isha`) with sun/moon marker.
- **FR-2.16**: Reminder offset (`At Time`, `5m`, `10m`), split Alert/Sound toggles, configurable glow color (synced to lines/dots), collapsed `Time Display` (`Scheduled Time` / `Countdown`), and configurable **`Show Before`** lead time (`10m` | `30m` | `60m`, default `60m`) so next prayer only appears on collapsed notch when within that window.

#### 5. Hydration
- **FR-2.17**: Daily water goal tracking with configurable active hours (`Start Hour–End Hour`), reminder interval (`15m–120m`), and daily glass goal.
- **FR-2.18**: Countdown pauses automatically when daily goal is reached (`DAILY GOAL REACHED`).
- **FR-2.19**: Reminder alert banner with quick `+ Drink` action, split Alert/Sound toggles, and glow color preset synced to the Daily Goal bar and `+1` button.

#### 6. Music
- **FR-2.20**: Universal media controller powered by bundled `MediaRemoteAdapter.framework` (`arm64` + `x86_64`) and `mediaremote-adapter.pl` with zero Automation or Accessibility permissions.
- **FR-2.21**: Event-driven streaming JSON updates (`stream --micros`), local playback time interpolation (`MusicPlaybackClock`), off-main-thread `ImageIO` thumbnail downsampling (`64px` mini / `640px` full) with SHA-256 hash deduplication, and strict child-process cleanup on disable/sleep/quit.
- **FR-2.22**: Collapsed Mini Notch indicator (rounded artwork thumbnail + 30fps equalizer bars while playing), Full Notch 3-line layout with rotating vinyl disc (holds current angle and full size on pause), interactive seek bar, and transport controls using global `musicGlowColor`.
- **FR-2.23**: Strictly opt-in **Synced Lyrics** via LRCLIB (`musicLyricsEnabled = false` default) with cache-first local `LyricsCache/` (`0700`/`0600`, 3-day negative TTL, `TrackMetadataNormalizer` unified SHA-256 key), inline preview, and **Fullscreen Sing Mode** (`40%` controls / `60%` auto-following read-only lyrics, `With Lyrics / Without Lyrics` spring toggle, **Reload Lyrics** button, and capsule dropdowns for Font Size, Sync `-1.25s..+1.25s`, and Speed `0.75×..1.25×`). Releases `NSHostingView` from RAM on close.
- **FR-2.24**: Strictly opt-in **HD Artwork Fallback** (`musicHDArtworkEnabled = false` default) using iTunes Search `600×600` artwork cached in memory (`NSCache`, max 12 items / 6 MB).

#### 7. Teleprompter
- **FR-2.25**: Multi-script manager persisted locally as JSON (`teleprompter_scripts.json`) with pin/unpin, inline add/edit, and `Clear Unpinned` confirmation.
- **FR-2.26**: Dual scroll modes: Auto-Scroll (runs timer only when playing) and manual keyboard nudge (`↑` / `↓`), plus `Space` Play/Pause shortcut.
- **FR-2.27**: Scroll speed slider, font size (`A-` / `A+`), subtle eye-line highlight, and floating always-on-top Pop Out window.

#### 8. Mirror
- **FR-2.28**: Strictly on-demand camera preview (never auto-starts when opening the tab; automatically stops when leaving Mirror or collapsing).
- **FR-2.29**: Horizontal flip toggle and floating always-on-top Pop Out window.

#### 9. Caffeine
- **FR-2.30**: Native `IOKit.pwr_mgt` Keep Awake utility (zero extra permissions) with quick presets (`15m`, `30m`, `1h`, `2h`, custom `1–999m`), default `30m` duration aligned with Timers row 2, live collapsed countdown, and completion alert.
- **FR-2.31**: Optional **Auto-disable on low battery** referencing `batteryLowAlertThreshold` from the Battery module.

#### 10. Battery
- **FR-2.32**: Read-only, event-driven battery monitor using `IOKit.ps` (`IOPSNotificationCreateRunLoopSource`) and `AppleSmartBattery` secondary metrics (Cycle Count, Power Draw W, Health fallback, Temperature) — focused solely on the Mac's built-in battery.
- **FR-2.33**: Time remaining estimates dynamically scaled to the user's configured `Full Charge` and `Low Battery` alert thresholds (with `mAh / mA` fallback to avoid stalling on `Calculating...`).
- **FR-2.34**: Bento UI with 24-segment radial ring, full-width smooth bezier `POWER DRAW` **Line Gradient Chart** (`Peak` • `Avg`), `CYCLES`, and `POWER` cards.
- **FR-2.35**: Edge-triggered smart alerts with 3% hysteresis debounce for Low Battery and Charge Limit / Full Charge, using split Alert/Sound toggles and configurable glow presets.
- **FR-2.36**: Global Battery color rule: **`< 5%` → Red**, **`<= Low Threshold` → Low Glow Color**, **`> Low Threshold` → Full Glow Color**.

### 4.3 Updates & Preferences
- **FR-3.1**: Sparkle 2 (`SPUStandardUpdaterController`) auto-update checks against `appcast.xml` on GitHub (`bybangdamar/hellonotch`) with EdDSA signature verification (`SUPublicEDKey`).
- **FR-3.2**: Custom menu bar status item (`MenuBarIcon` template from `assets/menubar.svg`) with `Open Hello Notch`, `Preferences...`, `Check for Updates...`, `Quit Hello Notch`.
- **FR-3.3**: Preferences, Teleprompter Pop Out, and Mirror Pop Out windows always center on the active screen's `visibleFrame`.
- **FR-3.4**: Explicit quit protection (`Cmd+Q` disabled to prevent accidental closure; quits via explicit button with native macOS `.alert` confirmation).

---

## 5. Non-Functional Requirements

| Category | Requirement |
| :--- | :--- |
| **Performance** | Near 0% idle CPU; no heavy polling loops for battery or paused timers. |
| **Privacy** | Zero telemetry; zero Location permission; camera activated strictly on user action. |
| **Permissions** | Outgoing Network (`YES`, solely for Sparkle), Camera (`YES`, on-demand Mirror), Location (`NO`), Accessibility (`NO`). |
| **Dependencies** | Only **Sparkle 2** (`2.11.1`) via Swift Package Manager. |
| **Security & Signing** | Release builds use Hardened Runtime (`ENABLE_HARDENED_RUNTIME=YES`), deep strict `codesign` verification, signed DMG, and SHA-256 checksum. Public Gatekeeper notarization requires a `Developer ID Application` certificate. |
| **Localization** | 100% English in-app UI copy. |

---

## 6. Packaging & Distribution

- Automated script: `scripts/build_dmg.sh` (must support both Apple Silicon `arm64` and Intel `x86_64`)
- Output artifacts:
  - `~/Desktop/HelloNotch.dmg` & `~/Desktop/HelloNotch.dmg.sha256` (styled `ULFO` image with `Hello Notch.app` → `Applications`)
  - `~/Desktop/HelloNotch.zip` & `~/Desktop/HelloNotch.zip.sha256` (Sparkle 2 archive)
- Sparkle feed: `appcast.xml` pointing to `https://github.com/bybangdamar/hellonotch/releases/download/v1.0.6/HelloNotch.zip` (signed with Sparkle's `sign_update`).

---

## 7. Release History & Upgrades

### v1.0.0 Baseline Upgrades

- **Dropzone**: One-click `.zip` archiving (`/usr/bin/zip` background process), native `QLPreviewPanel` Quick Look preview (`Space` / `Esc`), and independent `Auto-Clean` policy (`Never`, `After 1 hour`, `After 24 hours`, `On App Quit / Restart`).
- **Clipboard**: Automatic **JSON Prettify** on copy (`[.prettyPrinted, .sortedKeys]`, 512 KB guard) and independent `Auto-Clean` policy preserving pinned items.
- **Timers → Pomodoro & Stopwatch**: Updated Work presets (`25m`, `30m`, `45m`, `60m`, `Custom`), Break presets (`5m`, `10m`, `15m`, `20m`, `Custom`) inside both Break mode and the `"Time to break"` prompt, orange `chair.lounge` break iconography/glow, `Stop` button, auto-return to Work mode after Break, and compact `Copy Laps` icon button in Stopwatch.
- **Caffeine**: Auto-disable on low battery referencing `batteryLowAlertThreshold` from the Battery module.
- **Mirror**: Smooth `.medium` real-time preview with one-click photo capture (`camera.fill`), **Scale Bounce + Flash** animation, clipboard copy, and auto-save PNG to `~/Pictures/Hello Notch/`.

### v1.0.1 Release Updates
- **Light Theme & Adaptive Contrast**: Added `Light` skin mode (keeping minimized notch black for bezel blending), converted all module views, completion/alert banners, buttons, and Teleprompter detail bar to adaptive `.primary` colors, and added luminance-based `contrastForeground(on:)` in Timers.
- **Global Glow System**: Moved **Maximum Glow Time** (`1–30m`) and **Glow Animation** (`Pulse`, `Orbit`, `Dual Ripple`, `Edge Wave / Shimmer`, `Static Glow`) into *Preferences → General* with a 5s live notch preview; added `Tosca`, `Light`, and `Dark` glow color presets; switched default glow animation to `Edge Wave / Shimmer` and Pomodoro/Timer defaults to `Blue`. Implemented open-contour `NotchOpenOutlineShape` so Orbit & Shimmer never leak across the top bezel.
- **Hydration Deep Ocean Parallax**: Redesigned with 3 slow parallax wave layers (18s/24s/30s) synced to `hydrationGlowColor`, spring-animated water level, segmented capsule bar, hover/press button styles, adaptive light/dark hero ink, and 30fps `.drawingGroup()` optimization.
- **Prayer Times Bell Curve Redesign**: Full-width header + smooth `sin²` curve with 5 column-aligned prayer dots, pulsing current-time marker (advancing past Isha toward Fajr), and inline prev→next progress bar.
- **Clipboard Enhancements**: Split multi-file copies into individual clipboard items and filter copied files to `Image`/`Doc` types only (ignoring `.mp4`, `.mp3`, folders, etc.), plus fast staggered fade+blur entrance animation.
- **Polish & Fixes**: Hello Intro white pulsing glow + non-interactive intro guard + 3s menu peek (`isIntroPeeking`); smooth peek→collapsed transitions with matched `+3pt` notch height; Caffeine default set to 30m aligned to Timers row 2; Teleprompter reading lock prevents outside-click/cursor-exit collapse while in player mode; `Animatable` counting & progress animations across Battery, Timers, Caffeine, Hydration, and Prayer Times; AirDrop empty state matched to Shelf; Preferences `NSCursor` guard, Login Items error reset, redundant refresh removal, and dead code cleanup.

### v1.0.2 Release Updates
- **Notch Shape Themes**: Added `Obsidian Capsule` (floating Dynamic Island pill), `Stealth Micro` (6px micro fillet), and `Cupertino Classic` (default concave ears) with 5-second live glow preview on theme switch.
- **5-Step Notch Height Slider**: Replaced `Compact`/`Spacious` presets with a 5-step slider (`-4px` to `+4px`) controlling minimize & preview menu heights (width remains auto-expanding).
- **Background-Only Modules (`Show in Notch Bar`)**: Added independent bar visibility toggle for **Prayer Times**, **Hydration**, **Battery**, and **Clipboard** while keeping left/right wing separation intact, adding `"Hidden"` badges in **Menu Order**, smooth glow hide/show transitions (5s hold), and click-through live preview while reordering in Menu Order.
- **Focus Wording & Per-Module Glow Preview**: Renamed `Pomodoro` UI labels to `Focus`; changing any module's glow color expands the notch first and previews that color for 5 seconds.
- **Preferences Hierarchy & Launch at Login Card**: Reorganized *General* into 5 sections (`Startup`, `Appearance`, `Glow Effects`, `Interaction`, `Animation`), standardized module Preferences sections (`Module` → core → `Alerts & Display` → `Glow Effects`), and unified Launch at Login with `PermissionCardView`.
- **Performance, Memory & Storage Optimization**: Removed Bluetooth battery polling (`BluetoothBatteryProvider.swift` & `system_profiler` subprocess); made Mirror `CIContext` lazy with non-colliding millisecond PNG filenames; debounced `settings.objectWillChange` across 5 stores; cached post-Isha Prayer Times schedule and slowed polling to 5m; cleaned up stale `/tmp/Dropzone_*.zip` archives and orphaned `ClipboardImages/` thumbnails; fixed `jsonDetectionCache` leak in `ClipboardStore.prune(to:)`, daily `dismissedReminderKeys` reset, `NSCursor` push/pop guards, Hydration active-hours enforcement, immediate Hello Intro glow priority, and smooth upward Lock Screen auto-hide.
- **Custom Menu Bar Icon & Window Centering**: Replaced the default menu bar icon with the cleaned vector template `MenuBarIcon` (`assets/menubar.svg`), and ensured Preferences, Teleprompter Pop Out, and Mirror Pop Out windows always center on `screen.visibleFrame`.

### v1.0.4 Release Updates & Post-Release Polish
- **Unified Theme & Liquid Glass**: Separated **Liquid Glass** toggle with 5-step **Glass Tint** (`20%–100%`) and **Dark / Light / Auto** themes rendered deterministically via `NotchLiquidGlassSurface` across minimized, preview, and full notch states.
- **Notch Style & Height Polish**: Added visual thumbnail cards (`Capsule`, `Micro`, `Classic`), fixed horizontal swell with invariant `horizontalMargin`, kept `Capsule` pill-shaped when minimized, updated `Notch Height` to `-4px`–`0px` (default `0px`, previewing single-row bar only), and locked header icon positions on expand.
- **Display Support**: Added **Display Mode** in *Preferences → General* (`All Displays`, `Follow Cursor` via zero-wakeup `NSTrackingArea` sensors, and `Primary Display Only`).
- **Preferences, About & License Redesign**: Accent Line Indicator sidebar, dedicated `License` tab under `SYSTEM`, refreshed `About` view with **Request a Feature** GitHub link & updated social copy (`Enjoying Hello Notch? Get more useful apps at @bybangdamar`), and normal-level front-bringing when reopening Preferences from the notch.
- **Custom Notification Sound & Lifecycle**: Added lazy-cached `notif.mp3` chime (`NotificationSoundPlayer`), 5-second auto-hold when clicking *Open Hello Notch* from the menu bar, auto-hide on shutdown/sleep (`willPowerOffNotification` / `willSleepNotification`), and restored **Pomodoro** naming in Timers.
- **Hydration Polish**: Faster parallax wave speeds (`10s`/`15s`/`20s`) and **13 rising underwater bubbles** clipped inside the front wave `Canvas`.

### v1.0.6 Release Updates
- **Music & Media Controller**: Added `.music` right after `.hydration` by default using bundled `mediaremote-adapter` (zero new macOS permissions), Mini Notch indicator (artwork + equalizer bars), 3-line Full Notch layout with rotating vinyl disc (holds angle & size on pause), interactive seek bar, and global `musicGlowColor` styling.
- **Opt-in Synced Lyrics & Fullscreen Sing Mode**: Added `LyricsService` (LRCLIB, `TrackMetadataNormalizer`, unified SHA-256 key, `LyricsCache/` `0700`/`0600`), inline lyrics preview, `With Lyrics / Without Lyrics` spring toggle, 40/60 split layout, Reload Lyrics button, and capsule dropdowns for Font Size (5 presets), Sync (`-1.25s..+1.25s`), and Speed (`0.75×..1.25×`).
- **HD Artwork Fallback**: Added opt-in iTunes Search `600×600` artwork fallback (`musicHDArtworkEnabled = false` default, `NSCache` capped at 12 items / 6 MB).
- **Preferences & Updater Polish**: Moved **License** into **About** as a modal sheet with `×` close button, removed duplicate Font Size slider from Preferences → Music, and fixed **Check for Updates** in `.accessory` mode (activates app, lowers notch panel during modal, tracks `isCheckingForUpdates`, and shows inline `You're up to date` / `Update available` / error status).

### Architecture & Security Re-Engineering
- **Work Mode, Lunch Break & Eye Rest (Focus)**: Added scheduled **Work Mode** (`Start`/`End` hours + `Mon–Sun`), **Lunch Break** (5-option 30m-step Start/End with live duration calculation), and **Eye Rest** reminders with sleep/lock/wake safety reset, centralized `Alerts & Display` / `Glow Effects` settings, compact `Work` & `Eye Rest` header badges (hidden during off-hours), and collapsible Preferences sections with smooth disclosure animations.
- **Zero-Wakeup Hover Sensor & Two-Phase Backing Store**: Replaced permanent global `mouseMoved` monitoring with a native `NSTrackingArea` sensor panel (`NotchHoverSensorView`), installing global `mouseMoved` only while expanded/peeking/dragging. Added two-phase `NotchPanel` backing-store resizing (compact idle frame after `0.45s` collapse, synchronous full expansion before peek/expand/glow) to cut idle GPU/RAM overhead without flicker.
- **Event-Driven Scheduling & Zero Redundant Wakeups**: Replaced 15s Hydration polling and 30s Prayer Times polling with single precision `DispatchWorkItem` wakeups (plus sleep/lock pause); detached Mirror `AVCaptureVideoDataOutput` delegate during preview (attaches only for 1 snapshot frame) and released `CIContext` on close; paused `BatteryManager` RunLoop source when disabled; lowered glow animation cadence to 30fps and mounted `VisualEffectBackground` only when open.
- **Memory Optimization**: Persisted the selected Prayer city directly in `AppSettings` and switched `indonesia_cities.json` to on-demand loading (`PrayerCity.loadAllCities()`), unloaded inactive `Clipboard` / `Teleprompter` arrays from RAM when disabled, replaced full Retina clipboard image decode with `ImageIO` thumbnail downsampling (`480px`), added `8 MB` / `20`-item cache limits cleared on collapse/tab switch, and released Preferences + Pop-Out window `NSHostingView` hierarchies on close.
- **Modularization & Security Hardening**: Extracted `NotchShape`, `NotchOpenOutlineShape`, and glow border views into `HelloNotch/Core/NotchShapesAndGlow.swift` and `ExpandedModuleContentView` inside `NotchShellView.swift`. Added POSIX `"--"` separator + dangling-symlink validation to Dropzone `/usr/bin/zip`, enforced `0700` / `0600` owner-only permissions on local storage directories and JSON/thumbnail files, bounded pasteboard ingestion (`256 KB` text / `48 MB` raw image), and blocked control / Unicode BiDi spoofing characters during URL classification.
