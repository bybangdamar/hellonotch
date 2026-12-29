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

## 4. Performance & Memory Rules (Near-Zero Idle CPU)

1. **Event-Driven Over Polling**:
   - Prefer `DispatchWorkItem`, `NSWorkspace` (`willSleepNotification`, `didWakeNotification`, `screensDidSleepNotification`), `DistributedNotificationCenter` (`com.apple.screenIsLocked`), and `NSTrackingArea` (`NotchHoverSensorView`) over repeating `Timer` loops or permanent global `mouseMoved` monitors.
   - Battery uses `IOPSNotificationCreateRunLoopSource`; Hydration, Prayer Times, Eye Rest, and Local Receive inactivity auto-stop use single precision `DispatchWorkItem` wakeups.
2. **Pause Work When Hidden / Collapsed**:
   - Stop UI tick timers immediately when the notch collapses, pauses, or switches away from a tab (e.g. `MusicPlaybackClock` runs only while playing and expanded on `Music`).
   - Stop Mirror `AVCaptureSession` when leaving Mirror or collapsing; attach `AVCaptureVideoDataOutput` only during snapshot capture and release `CIContext` on close.
3. **No Heavy Counting Animations**:
   - Do **not** add `Animatable` / `number ++` counting animations in **Timers** (Pomodoro, Break, Timer, Stopwatch) or **Hydration**. Render live values with plain `.monospacedDigit()` `Text(...)`.
4. **Image & Cache Bounds**:
   - Decode thumbnails off the main thread using **`ImageIO` (`CGImageSourceCreateThumbnailAtIndex`)**.
   - Music artwork: `64px` mini / `640px` full, SHA-256 hash deduplication, opt-in HD artwork `NSCache` capped at `12` items / `6 MB`.
   - Clipboard images: `480px` downsampled thumbnails, `8 MB` / `20`-item RAM cache cleared on collapse or tab switch.
   - Release unused `NSHostingView` trees on Preferences, Pop-Out, Fullscreen Lyrics, and QR Zoom window close.
5. **Two-Phase Backing Store**:
   - Keep `NotchPanel` shrunk to its compact idle frame after collapse (`0.45s` settle) and restore synchronously via `onWillRequireFullPanel` before peek/expand/glow.
6. **Subprocess & Server Hygiene**:
   - Terminate child `Process` instances cleanly (`terminate()` + close pipes) on disable, `deinit`, and `applicationWillTerminate` (zero orphaned `/usr/bin/perl` processes).
   - Keep `LocalReceiveServer` strictly OFF by default (zero open sockets when idle) and stream uploads directly to `.part` files on disk via `FileHandle` (never buffer large files in RAM).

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
