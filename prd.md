# Hello Notch — Product Requirements Document (PRD)

- **Product Name**: Hello Notch
- **Current Version**: `1.0.10` (build `11`)
- **Last Updated**: `2027-01-02`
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
- **FR-1.6**: Configurable `Notch Style` (`Capsule` / `Micro` / `Classic` visual thumbnail cards), `Theme` (`Dark` / `Light` / `Auto`), independent `Frosted Glass` toggle with 5-step `Glass Tint` (`20%–100%`) applied consistently across minimized, preview, and full states, 5-step `Notch Height` slider (`-4px` to `0px`, default `0px`, previewing single-row module bar only), `Display Mode` (`All Displays` / `Follow Cursor` / `Primary Display Only`), `Open Animation` (5 presets + 10-step duration), global `Glow Effects` (5 styles + 11 color presets + `Maximum Glow Time`), `Show Border`, and `Show Shadow Glow`.
- **FR-1.7**: Background-only mode (`Show in Notch Bar`) for **Prayer Times**, **Hydration**, **Battery**, and **Clipboard** so alerts/reminders/history keep running while hidden from the notch bar.
- **FR-1.8**: Clicking **Open Hello Notch** from the menu bar opens the notch and holds it open for **5 seconds** even when the cursor is outside (hands off immediately on hover-in). Auto-hides upward on Lock Screen, Sleep, and Shutdown (`willPowerOffNotification`).

### 4.2 Module Requirements (10 Total Modules)

#### 1. Dropzone (Shelf, AirDrop & Scan to Send)
- **FR-2.1**: Always-enabled module for dragging and staging local files (Copy or Move mode), one-click `.zip` archiving (`/usr/bin/zip`), native Quick Look (`Space` / `Esc`), and independent `Auto-Clean` policy.
- **FR-2.2**: One-click AirDrop sharing for staged items or direct drops (configurable folder support).
- **FR-2.3**: Reliable hover remove button (`×`) on staged item tiles and optional file count badge.
- **FR-2.4**: Optional auto-reset transfer mode when shelf becomes empty.
- **FR-2.4a**: **Scan to Send File (Local Wi-Fi Receive)**: zero-dependency `Network.framework` (`NWListener`) server strictly OFF by default with ephemeral port, fresh 24-byte `SecRandomCopyBytes` token, streaming multipart upload (`1 GiB`/file max + free disk check), strict filename sanitization, auto-categorization into `~/Documents/Hello Notch/{image,document,music,video,other}/` (`0700`/`0600`), inline Hello Notch icon web uploader, clickable QR zoom window, collapsed live indicator, and fail-closed auto-stop on `Stop`, Sleep, Lock Screen, inactivity timeout (`10/15/30 min`), and quit.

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
| **Permissions** | Outgoing Network (`YES`, Sparkle 2 + opt-in LRCLIB / iTunes Search), Camera (`YES`, on-demand Mirror), Local Network (`YES`, on-demand Scan to Send), Location (`NO`), Accessibility (`NO`), Automation (`NO`). |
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

## 7. Related Documentation

- **Release History**: See [CHANGELOG.md](CHANGELOG.md)
- **Design & UI Tokens**: See [DESIGN.md](DESIGN.md)
- **Engineering & Performance**: See [ENGINEERING.md](ENGINEERING.md)
- **Security & Privacy**: See [SECURITY.md](SECURITY.md)
- **Build & Release Guide**: See [RELEASE.md](RELEASE.md)
