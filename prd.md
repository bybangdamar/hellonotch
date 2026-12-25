# Hello Notch — Product Requirements Document (PRD)

- **Product Name**: Hello Notch
- **Current Version**: `1.0.0` (build `1`)
- **Bundle Identifier**: `com.damar.Hello Notch`
- **Platform**: macOS `15.6+` (Apple Silicon & Intel)
- **Repository**: [github.com/bybangdamar/hellonotch](https://github.com/bybangdamar/hellonotch)
- **Maintainer**: `@bybangdamar`

---

## 1. Product Vision & Purpose

Hello Notch transforms the MacBook camera notch into a sleek, lightweight, and customizable productivity hub. It consolidates everyday micro-tools — file staging, clipboard history, timers, offline prayer times, hydration reminders, teleprompter scripts, an on-demand mirror, and battery analytics — right at the top edge of the screen without cluttering the dock, desktop, or menu bar.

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
  - **Right (3 + pinned Settings)**: `Teleprompter`, `Mirror`, `Battery`, `Settings`
- **FR-1.3**: Cross-side drag-and-drop reordering in **Preferences → Menu Order** (max 5 items per side; `Settings` pinned right).
- **FR-1.4**: Reset active tab to `defaultModule` (`Dropzone` by default) upon collapsing.
- **FR-1.5**: Compact collapsed indicator showing **icon only on the left** and **detail value on the right** with dynamic auto-width matching real physical notch height.
- **FR-1.6**: Configurable `Skin Mode` (`Dark Solid` / `Adaptive Glass`), `Notch Size` (`Compact` / `Spacious`), `Open Animation` (5 presets + 10-step duration), `Show Border`, and `Show Shadow Glow`.

### 4.2 Module Requirements (8 Total Modules)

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
- **FR-2.8**: **Pomodoro**: Work/Break cycles, quick presets (`15m`, `25m`, `45m`, `60m`), custom duration (`1–999m`, 3-digit input box), Start/Pause/Reset, break reminder banner, and optional glow + notification + sound.
- **FR-2.9**: **Timer**: Quick presets (`1m`, `5m`, `10m`, `15m`), custom `MMM:SS` input (max 3-digit minutes), millisecond display shown only after starting, Start/Pause/Resume/Stop/Reset, completion glow + notification + sound.
- **FR-2.10**: **Stopwatch**: Low-CPU elapsed time calculation (`Date().timeIntervalSince(...)`), millisecond display shown only after starting, horizontal scrollable lap list, Start/Pause/Resume/Lap/Stop/Reset.
- **FR-2.11**: Independent glow color presets for Pomodoro, Timer, and Stopwatch; optional collapsed countdown indicator.

#### 4. Prayer Times
- **FR-2.12**: 100% offline astronomical prayer calculation in pure Swift (`Fajr`, `Sunrise`, `Dhuhr`, `Asr`, `Maghrib`, `Isha`).
- **FR-2.13**: Selectable calculation methods with description: `Kemenag RI`, `MWL`, `ISNA`, and `Umm al-Qura`.
- **FR-2.14**: Searchable offline city picker backed by bundled `indonesia_cities.json` (243 Kota/Kabupaten across 38 provinces) plus optional manual Latitude/Longitude fallback.
- **FR-2.15**: Two-column UI featuring live `HH:mm:ss left` countdown, progress bar, city/method labels, and time-proportional curved solar arc (`Fajr → Isha`) with sun/moon marker.
- **FR-2.16**: Reminder offset (`At Time`, `5m`, `10m`), split Alert/Sound toggles, configurable glow color (synced to lines/dots), collapsed `Time Display` (`Scheduled Time` / `Countdown`), and configurable **`Show Before`** lead time (`10m` | `30m` | `60m`, default `60m`) so next prayer only appears on collapsed notch when within that window.

#### 5. Hydration
- **FR-2.17**: Daily water goal tracking with configurable active hours (`Start Hour–End Hour`), reminder interval (`15m–120m`), and daily glass goal.
- **FR-2.18**: Countdown pauses automatically when daily goal is reached (`DAILY GOAL REACHED`).
- **FR-2.19**: Reminder alert banner with quick `+ Drink` action, split Alert/Sound toggles, and glow color preset synced to the Daily Goal bar and `+1` button.

#### 6. Teleprompter
- **FR-2.20**: Local script editor persisted to disk (`teleprompter_script.txt`) with `Clear Script` native confirmation in Preferences.
- **FR-2.21**: Dual scroll modes: Auto-Scroll (runs timer only when playing) and manual keyboard nudge (`↑` / `↓`), plus `Space` Play/Pause shortcut.
- **FR-2.22**: Scroll speed slider, font size (`A-` / `A+`), subtle eye-line highlight, and floating always-on-top Pop Out window.

#### 7. Mirror
- **FR-2.23**: Strictly on-demand camera preview (never auto-starts when opening the tab; automatically stops when leaving Mirror or collapsing).
- **FR-2.24**: Horizontal flip toggle and floating always-on-top Pop Out window.

#### 8. Battery
- **FR-2.25**: Read-only, event-driven battery monitor using `IOKit.ps` (`IOPSNotificationCreateRunLoopSource`) and `AppleSmartBattery` secondary metrics (Cycle Count, Power Draw W, Health fallback, Temperature).
- **FR-2.26**: Time remaining estimates dynamically scaled to the user's configured `Full Charge` and `Low Battery` alert thresholds (with `mAh / mA` fallback to avoid stalling on `Calculating...`).
- **FR-2.27**: Bento UI with 24-segment radial ring, full-width smooth bezier `POWER DRAW` **Line Gradient Chart** (`Peak` • `Avg`), `CYCLES`, and `POWER` cards.
- **FR-2.28**: Edge-triggered smart alerts with 3% hysteresis debounce for Low Battery and Charge Limit / Full Charge, using split Alert/Sound toggles and configurable glow presets.
- **FR-2.29**: Global Battery color rule: **`< 5%` → Red**, **`<= Low Threshold` → Low Glow Color**, **`> Low Threshold` → Full Glow Color**.

### 4.3 Updates & Preferences
- **FR-3.1**: Sparkle 2 (`SPUStandardUpdaterController`) auto-update checks against `appcast.xml` on GitHub (`bybangdamar/hellonotch`) with EdDSA signature verification (`SUPublicEDKey`).
- **FR-3.2**: Menu bar status item (`Open Hello Notch`, `Preferences...`, `Check for Updates...`, `Quit Hello Notch`).
- **FR-3.3**: Explicit quit protection (`Cmd+Q` disabled to prevent accidental closure; quits via explicit button with native macOS `.alert` confirmation).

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

- Automated script: `scripts/build_dmg.sh`
- Output artifacts:
  - `~/Desktop/HelloNotch.dmg` (styled `ULFO` image with `Hello Notch.app` → `Applications`)
  - `~/Desktop/HelloNotch.dmg.sha256`
- Sparkle feed: `appcast.xml` pointing to `https://github.com/bybangdamar/hellonotch/releases/download/v1.0.0/HelloNotch.zip` (requires signing zip with Sparkle's `sign_update` before publishing).

---

## 7. Phase 9 (v1.0.4) Upgrades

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
