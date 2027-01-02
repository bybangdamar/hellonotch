# Hello Notch — Engineering Guide

This document defines the architecture, concurrency conventions, code style, and CPU/RAM performance invariants for **Hello Notch** (`macOS 15.6+`, Universal Binary `arm64` & `x86_64`).

---

## 1. Repository Architecture

```text
Hello Notch/
├── App/              # @main entry point, AppDelegate, status item, window lifecycle
├── Core/             # NotchShellView, NotchShapesAndGlow, NotchWindowController, AppSettings,
│                     # NotchState, NotchGeometry, NotchAlertBanner, NotchColorSystem,
│                     # LiquidGlassSurface, NotificationSoundPlayer, UpdaterController (Sparkle 2)
├── Models/           # NotchModule, AppPreferencesTypes, ShelfItem
├── Modules/
│   ├── AirDrop/      # Quick AirDrop sharing service & UI
│   ├── Battery/      # Event-driven IOKit.ps monitor & bento UI
│   ├── Clipboard/    # Local NSPasteboard history, JSON prettify, Vision OCR/QR
│   ├── Hydration/    # Daily goal tracking, Deep Ocean Parallax waves & interval reminders
│   ├── Mirror/       # On-demand AVCaptureSession preview, capture & Pop Out
│   ├── Music/        # mediaremote-adapter engine, vinyl disc UI, LRCLIB lyrics & Sing Mode
│   ├── PrayerTimes/  # Offline astronomical calculator + indonesia_cities.json (514 cities)
│   ├── Shelf/        # Drag-and-drop staging, Quick Look, Zip, Local Wi-Fi Receive (Scan to Send)
│   ├── Teleprompter/ # Auto/manual scroll script reader & Pop Out
│   └── Timers/       # Pomodoro (+ Work Mode / Lunch Break / Eye Rest), Timer, Stopwatch
└── Preferences/      # General, Menu Order (cross-side drag & drop), Module settings, About (+ License sheet)
```

---

## 2. Concurrency & Actor Isolation

- **Project Default**: `SWIFT_DEFAULT_ACTOR_ISOLATION = "MainActor"` and `SWIFT_APPROACHABLE_CONCURRENCY = "YES"` are enabled in `HelloNotch.xcodeproj/project.xcproj`.
- Every new Swift type defaults to `@MainActor`.
- Background networking, file parsing, image processing, and subprocess helpers (e.g. `MediaRemoteAdapterService`, `LocalReceiveServer`, `LyricsDiskCache`) **must** be explicitly marked `nonisolated`.
- Use `@preconcurrency import UserNotifications` when capturing `UNUserNotificationCenter` inside `@Sendable` callbacks to avoid Swift 6 isolation warnings.
- UI stores (`ShelfStore`, `LocalReceiveStore`, `MusicStore`, etc.) stay `@MainActor final class ...: ObservableObject`.
- Debounce `settings.objectWillChange` listeners (typically `80–100ms` on `RunLoop.main`) so slider drags do not trigger repeated heavy work.

---

## 3. `.accessory` App Window & Alert Rules

Hello Notch runs with `NSApp.setActivationPolicy(.accessory)`. Follow these rules whenever presenting windows, alerts, or popups:

- **Native Alerts**: Always use `NotchNativeAlert.confirm(...)` so `.notchZoneModalWillBegin` / `.notchZoneModalDidEnd` lower the notch panel below AppKit's `modalPanel` level and `NSApp.activate(ignoringOtherApps: true)` brings the alert cleanly to the front.
- **Sparkle 2 (`UpdaterController`)**: Always activate the app and lower the notch panel when handling manual or scheduled update checks; surface active sessions if `updater.sessionInProgress` is true so buttons never feel dead.
- **Floating & Pop-Out Windows**: Center on `screen.visibleFrame`, use `Esc` / `×` dismissal, and release `NSHostingView` from RAM on close (`orderOut(nil)` + `contentView = nil`).

---

## 4. Performance, Memory & Size Rules (Near-Zero Idle CPU)

1. **Event-Driven Over Polling & Zero-Root-Invalidation Timers**:
   - Prefer `DispatchWorkItem`, `NSWorkspace` (`willSleepNotification`, `didWakeNotification`, `screensDidSleepNotification`), `DistributedNotificationCenter` (`com.apple.screenIsLocked`), and `NSTrackingArea` (`NotchHoverSensorView`) over repeating `Timer` loops or permanent global `mouseMoved` monitors.
   - **No 1 Hz `@Published` ticks on root-observed stores**: `TimersStore` (Pomodoro, Countdown, Stopwatch, Eye Rest) uses `targetEndTime` + one-shot `DispatchWorkItem` completion and renders live digits inside leaf `TimelineView` nodes gated on active display; `CollapsedStatusInfo.measureWidth` caches digit-normalized widths.
   - Battery uses `IOPSNotificationCreateRunLoopSource`; Hydration, Prayer Times, Eye Rest, Shelf/Clipboard auto-clean (`0` wakeups when empty), and Local Receive inactivity auto-stop use single precision `DispatchWorkItem` wakeups.
   - Clipboard pasteboard polling runs at `2.5s` (`tolerance = 0.8s`) while active, paired with instant `checkNowIfNeeded()` on notch hover/expand.
   - Global `leftMouseDragged` monitors are installed only when `enableShelf || enableAirDrop` (removed on screen lock) and gated by fast top-edge coordinate checks + `NSPasteboard(name: .drag)` change-count/file-type validation.
2. **Pause Work & Offload Static Motion to GPU**:
   - Stop UI tick timers immediately when the notch collapses, pauses, or switches away from a tab (e.g. `MusicPlaybackClock` runs only while playing and expanded on `Music`).
   - Keep Mini Notch music artwork **static** (`18×18pt` rounded image); in Full Notch / Fullscreen, drive `MusicVinylDiscView` rotation via GPU CoreAnimation (`CABasicAnimation` + QA1673 `speed = 0` / `timeOffset` pause freeze).
   - Render GPU Metal `.colorEffect` shaders directly without `.drawingGroup` offscreen render textures: `HydrationLiquidShader.metal` (`24 FPS` steady / `60 FPS` during splash & drain, active only while Hydration is expanded) and `AlbumAuraShader.metal` / `lyricActiveSheen` (`24 FPS`, paused when playback pauses, lyrics are hidden, or display is inactive).
   - Mini Notch synced lyrics use `MiniNotchLyricTimelineSchedule` to wake strictly at the next lyric line timestamp.
   - Stop Mirror `AVCaptureSession` when leaving Mirror or collapsing; attach `AVCaptureVideoDataOutput` only during snapshot capture and release `CIContext` on close.
3. **No Heavy Counting Animations**:
   - Do **not** add `Animatable` / `number ++` counting animations in **Timers** (Pomodoro, Break, Timer, Stopwatch) or **Hydration**. Render live values with plain `.monospacedDigit()` `Text(...)`.
4. **Lazy Cold-Start, Spill-to-Disk & Cache Bounds**:
   - **Lazy Controllers**: `UpdaterController` defers `SPUStandardUpdaterController` instantiation until a weekly check is due or user-triggered. `MirrorCameraManager`, Pop-Out windows, and Fullscreen Lyrics are created on demand.
   - **Deferred Startup Disk Maintenance**: Delay Shelf temp archive cleanup (`10s`), Clipboard orphan cleanup (`8s`), one-time post-update cache cleanup (`9s`, routing `LyricsCache` through `MusicStore.clearLyricsCache()`), and `LyricsCache/` startup maintenance (`10s`) so launch stays instant.
   - **Surface-Scoped Loading**: `TeleprompterManager` loads scripts on demand and unloads them when `activeSurfaceIDs` is empty (across Notch, Pop-Out, and Preferences).
   - **Image & Text Spill-to-Disk**: Decode thumbnails off the main thread using **`ImageIO` (`CGImageSourceCreateThumbnailAtIndex`)**. Clipboard stores original images in `ClipboardImages/` (`480px` thumbs in `8 MB` / `20`-item `NSCache` cleared on collapse/tab switch) and spills text payloads `> 2 KB` to `ClipboardTexts/` (`0700`/`0600`) with short previews + SHA-256 hash in RAM.
   - **Music Artwork**: Hash base64 artwork zero-copy (`withUTF8` → `SHA256Digest`), decode `64px` mini-only while collapsed, decode `640px` `fullArtwork` on demand when Full Notch / Fullscreen opens, and evict `fullArtwork` + HD `NSCache` (`12` items / `6 MB`) on collapse.
   - Release unused `NSHostingView` trees on Preferences, Pop-Out, Fullscreen Lyrics, and QR Zoom window close (`contentView = nil`).
5. **Two-Phase Backing Store**:
   - Keep `NotchPanel` shrunk to its compact idle frame after collapse (`0.45s` settle) and restore synchronously via `onWillRequireFullPanel` before peek/expand/glow.
6. **Subprocess & Server Hygiene**:
   - Terminate/suspend `/usr/bin/perl` (`mediaremote-adapter.pl`) cleanly (`terminate()` + close pipes) on disable, sleep/screen-sleep/lock, hidden collapsed mode, `deinit`, and `applicationWillTerminate` (zero orphaned processes).
   - Keep `LocalReceiveServer` strictly OFF by default (zero open sockets when idle) and stream uploads directly to `.part` files on disk via `FileHandle` (never buffer large files in RAM).
7. **Bundle & DMG Size Hygiene**:
   - Because `HelloNotch/` uses synchronized Xcode folder membership, never keep unused fonts, raw design files, or dead assets inside `HelloNotch/` (store source artwork in root `assets/`).
   - Keep `"ASSETCATALOG_COMPILER_INCLUDE_ALL_APPICON_ASSETS": "NO"`, optimize PNG assets losslessly, generate DMG `background.tiff` as 24-bit opaque RGB LZW (two-step `tiffutil -cathidpicheck` then `-lzw`), and build `.VolumeIcon.icns` with unique slices up to `512×512`.

---

## 5. Code Style & UI Consistency

- **100% English In-App UI Copy**: All SwiftUI labels, tooltips, notifications, alerts, Preferences descriptions, and the embedded mobile web uploader HTML/JS must be in English.
- **Global Reusable Components**:
  - Colors & contrast: derive buttons, icons, arcs, bars, equalizer waves, and dots from `NotchAccentPalette` (`HelloNotch/Core/NotchColorSystem.swift`) — never hardcode duplicate tint logic per module.
  - Buttons: use `HoverCapsuleButtonStyle` and `HoverCircleIconButtonStyle` (`HelloNotch/Core/NotchButtonStyles.swift`).
  - Controls: use `PreferencesSegmentedControl`, `NotchAlertBanner`, `NotchLiquidGlassSurface`, and `LiquidGlassCard`.
  - Cursor feedback: attach `.pointerOnHover()` with balanced `NSCursor` push/pop guards.
- **Module Visibility & Preferences**:
  - Support `Show in Notch Bar` (background-only mode) cleanly for background modules (`Music`, `Prayer Times`, `Hydration`, `Battery`, `Clipboard`).
  - Standard Preferences section order: `Module` → core controls → `Alerts & Display` → `Glow Effects`, with `spring(response: 0.28, dampingFraction: 0.90)` disclosure animations.
  - Keep **License** inside **About** as a modal sheet with a circular `×` close button.
