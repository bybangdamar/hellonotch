# Hello Notch — Changelog

All notable changes to **Hello Notch** are documented in this file.

---

## v1.0.10 (Build 11) — 2027-01-02

### Added
- **Liquid & Frosted Glass Modes (`GlassEffectMode`)**: Added native macOS 26+ `NSGlassEffectView` **Liquid** glass mode with real WindowServer optical refraction (gracefully falling back to **Frosted** `NSVisualEffectView` on macOS 15.6+), plus `isFloatingPanel = true` overlay stability when Preferences is active.
- **Synced Lyrics Candidate Picker (`LyricsCandidatePickerView`)**: Added manual lyrics version browsing and selection with `Fetch Latest` refresh, **Auto-Match** reset, and expanded `LyricsService` matching/scoring.

### Improved
- **Battery Charging Flow & Icon**: Added animated energy-flow pulse across the 24-segment ring while charging, `bolt.fill` charging indicator on the `POWER` card, and updated the module icon to `battery.100percent.bolt`.
- **Prayer Times Layout & Visual Polish**: Refined the Prayer Times view and countdown display.
- **Hydration & Music Shader Performance**: Removed `.drawingGroup` offscreen render textures on Metal `.colorEffect` shaders, lowered idle Hydration frame rate to `24 FPS` with fast air-pixel early-exit, Beer-Lambert depth shading, capillary wall meniscus, and 3-tap forward-difference splash normals.
- **Lifecycle & Preferences Polish**: Added `screensDidSleepNotification` handling in `NotchWindowController`, updated **Frosted Glass** / **Liquid Glass** labels and controls in Preferences, refined `Scan to Send` server handling, and updated `ENGINEERING.md`, `design.md`, and `prd.md`.

---

## v1.0.9 (Build 10) — 2026-12-31

### Improved
- **Redesigned Scan to Send Web Uploader**: Updated the self-contained local Wi-Fi uploader page in `LocalReceiveServer.swift` with a cleaner layout (header directly on `#F8FAFC` canvas, `Active` pill badge, spacious rounded dropzone card with updated copy *"Send files seamlessly / Tap below or drag & drop items directly into your Mac."*, standalone `TRANSFERS` card list with `Clear completed`, slim progress bars, and lock footer).
- **Whole-Window Drag & Drop**: Dropping files anywhere on the Scan to Send web page (even outside the dropzone card) now queues uploads directly with anti-flicker `dragDepth` highlighting and prevents the browser from navigating away.
- **Metal Shaders & Visual Polish**: Added `HydrationLiquidShader.metal` (Hydration liquid wave shader), `AlbumAuraShader.metal` (fluid album aura backdrop for Fullscreen Music lyrics), and updated `HelloIntroView.swift`, and whitelisted compiled `default.metallib` in `scripts/build_dmg.sh`.
- **Automatic Post-Update Cache Cleanup**: Added a one-time, explicit-whitelist cleanup in `AppDelegate` when `CFBundleVersion` changes (`URLCache.shared`, `~/Library/Caches/id.hello.notch/`, `LyricsCache/`, abandoned `.incoming/` staging files, and temp `Dropzone_*.zip` archives). Preserves all user data including `~/Pictures/Hello Notch/` Mirror snapshots, received Scan to Send files, Clipboard history, Teleprompter scripts, and active `UserDefaults`.

---

## v1.0.8 (Build 9) — 2026-12-30

### Improved
- **Near-Zero Idle CPU (Event-Driven Timers & Scheduling)**: Replaced 1 Hz `@Published` mutations on `TimersStore` with one-shot `DispatchWorkItem` completion timers and leaf `TimelineView` rendering; replaced repeating `Timer` loops in `ShelfStore` and `ClipboardStore` with event-driven `DispatchWorkItem` auto-clean scheduling (sleep-aware); added exact-timestamp `MiniNotchLyricTimelineSchedule` and guarded global drag `NSEvent` monitors (uninstalled when disabled or locked, cached pasteboard change count).
- **Major RAM Reduction & Lazy Initialization**: Lazy-initialized `SPUStandardUpdaterController` (only instantiated when a check is due), `MirrorCameraManager`, Pop-Out windows, and `FullscreenLyricsWindowController`; added `activeSurfaceIDs` gating on `TeleprompterManager` so scripts unload when unused; spilled Clipboard text payloads `> 2 KB` to disk (`ClipboardTexts/`, `0700`/`0600`) with SHA-256 deduplication and deferred orphan cleanup; decoded Mini Notch music artwork only while collapsed and evicted `fullArtwork` after surface fade-out; hashed artwork in `MediaRemoteAdapterService` with `SHA256Digest` to avoid holding full base64 strings.
- **App & DMG Size Optimization**: Removed unused bundled `PlaywriteTZ-Regular.ttf` / `OFL-PlaywriteTZ.txt` from `HelloNotch/Resources/`; losslessly recompressed all `AppIcon.appiconset` PNGs; updated `scripts/build_dmg.sh` to build a custom minimal `.VolumeIcon.icns`, 24-bit opaque RGB LZW multi-page HiDPI `.background/background.tiff`, verify `Contents/Resources`, and enforce DMG (`8.50 MB`) / ZIP (`7.50 MB`) size budget warnings.

---

## v1.0.7 (Build 8) — 2026-12-30

### Added
- **Quiet Weekly Sparkle 2 Auto-Update Flow**: Silent background checks governed by a Monday catch-up schedule (5-minute launch delay, updates `lastSuccessfulUpdateCheckTimestamp` only on success), separate `Later` (Mini Notch only) vs `Skip This Version` persistence, lowest-priority idle Mini Notch update banner with **Light** default glow, Full Notch update prompt reusing `NotchCompletionView` + app icon, `6pt` static accent dot on pinned **Settings** and **About** sidebar, dynamic Menu Bar item, and **About → UPDATES** preferences card.
- **Terms of Service & Privacy Policy**: Added `TERMS_AND_PRIVACY.md` and an in-app **Terms of Service & Privacy Policy** sheet under **About → SUPPORT & LEGAL** with shared `@bybangdamar` social buttons (Light & Dark adaptive).
- **Transparent Permissions Page**: Grouped **Preferences → Permissions** into **OPTIONAL PERMISSIONS** (Camera, Local Network, Notifications) and **SYSTEM INTEGRATION** (Launch at Login) with plain **Privacy-First Design** header and animated **Refresh → ✓ Updated** button.
- **Playwrite South Africa Hello Intro**: Replaced `hello.svg` with OFL-licensed `hello-playwrite-za.svg` (stroke-drawn animation + thickened outline), archived `THIRD_PARTY_LICENSES/Playwrite_ZA_OFL.txt`, and added the license entry in **LicensePreferencesView**.
- **Scan to Send File (Local Wi-Fi Receive)** inside **Dropzone**:
  - Zero-dependency local HTTP receive server (`Network.framework` `NWListener`) with ephemeral port, fresh 24-byte `SecRandomCopyBytes` token, constant-time validation, streaming multipart uploads (`1 GiB`/file max + free disk check), strict filename sanitization, and automatic folder categorization under `~/Documents/Hello Notch/{image,document,music,video,other}/` (`0700`/`0600`).
  - Self-contained offline mobile web uploader featuring the inline **Hello Notch** icon, multi-file upload queue, real-time progress bars, and graceful **Session Ended** state.
  - 2-column Notch Receive UI with clickable **QR Code** (opens zoomed floating panel with caption, `Copy Link`, and `Esc` close), **`Active in MM:SS`** live countdown, **`Stop`** button, how-to description, and clean **`Received Files`** list with `Reveal` action.
  - Collapsed notch live indicator (`qrcode` + live `MM:SS` countdown) clicking straight to **Dropzone → Receive**.
  - **Preferences → Dropzone → Scan to Send (Local Receive)** with `Auto-Stop Timeout` (`10 / 15 / 30 min`), `Save Location`, `Open in Finder`, and alert/sound toggles.
  - Fail-closed lifecycle: auto-stops on `Stop`, Sleep, Screen Sleep, Lock Screen, inactivity timeout, and quit.

### Improved
- **Lossless Zero-RAM Clipboard Images**: Stores original `.png`/`.tiff` bytes directly on disk (`HelloNotch YYYY-MM-DD HHmmss.png`/`.tiff`, `0700`/`0600`), writes `NSURL` directly on paste, decodes 480px thumbnails on demand for grid previews, and deletes files automatically on remove/clear/prune.
- **Mini Notch Priority & Music Polish**: Latest-active priority between Music & running Timer, Battery low/full alerts above Music & Timer, auto-pause Music once when Prayer reminder triggers, live `-M:SS` time left in Mini Notch Music, smooth bottom-to-top spring lyric strip below Mini Notch, Chrome tab hover/click fix in Preview Mode, synced Sync/Speed dropdowns in Full Notch Music, `MusicVinylDiscView` in Mini Notch, and smooth morphing portal transition between Full Notch and Fullscreen Music.
- **About & Window Stability**: Scrollable **About** page with wrapped description, blended update banner card, `Hello Notch vX.Y.Z (B)` + `Updated MMM d, yyyy` header, Light/Dark adaptive social buttons, and `constrainFrameRect(_:to:)` override on `NotchPanel`/`NotchSensorPanel` so AppKit never pushes the Mini Notch below the menu bar during Sparkle modal elevation.
- **Fixes**: Fixed Mini Notch Prayer right-side text truncation (`en_US_POSIX` formatter), Hydration unused variable warning, hover-then-click opening Full Notch Update view, and Music artwork/timeline/seek edge cases.
- **CPU & Memory Optimization**: Removed `Animatable` / `number ++` counting animations from **Timers** and **Hydration**, paused Music ticks/animations on lock/sleep, and coalesced seeks in `MediaRemoteAdapterService`.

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
