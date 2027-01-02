# Hello Notch — Agent Instructions

Concise index and non-negotiable rules for working in **Hello Notch** (`macOS 15.6+`, SwiftUI, Universal Binary `arm64` & `x86_64`). Read the linked files on demand for the task you are working on.

## Documentation Map

| File | When to Read |
| :--- | :--- |
| [PRD.md](PRD.md) | Product goals, non-goals, and functional requirements (all 10 modules). |
| [DESIGN.md](DESIGN.md) | Notch geometry, theme/Frosted Glass tokens, glow rules, UI specs, and Preferences layout. |
| [CHANGELOG.md](CHANGELOG.md) | Release history from `v1.0.0` to current. |
| [ENGINEERING.md](ENGINEERING.md) | Folder structure, `MainActor`/`nonisolated` concurrency, `.accessory` alert rules, CPU/RAM optimization, and code/UI style. |
| [SECURITY.md](SECURITY.md) | Permissions (`Info.plist`), `0700`/`0600` storage, Local Receive hardening, Pasteboard/BiDi filtering, `/usr/bin/zip` safety, and code signing. |
| [RELEASE.md](RELEASE.md) | **Only when explicitly asked to build or release**: Universal DMG/ZIP packaging, `.DS_Store` checks, Sparkle 2 `sign_update`, Release Note draft, and Git Commit/Tag format. |

## Non-Negotiable Rules

1. **Build & Release Scope**:
   - **Debug Build** (`xcodebuild -project HelloNotch.xcodeproj -scheme HelloNotch -configuration Debug build CODE_SIGNING_ALLOWED=NO`) may be run as a quick compile check after edits.
   - **Release Build & Packaging**, version bumps, **Draft Release Metadata**, and **Git Commit & Tag** drafts must **only** be run/output when the user explicitly asks to **build** or **release**.
2. **Minimum OS**: Keep `MACOSX_DEPLOYMENT_TARGET = 15.6` unless explicitly instructed otherwise.
3. **Permissions & Privacy**: Offline-first, zero telemetry. Only `NSCameraUsageDescription` (on-demand Mirror) and `NSLocalNetworkUsageDescription` (on-demand Scan to Send) are allowed in `Info.plist`. Never add Location, Accessibility, or Automation permissions.
4. **Concurrency**: Project uses `SWIFT_DEFAULT_ACTOR_ISOLATION = "MainActor"`. Mark background networking, file I/O, and subprocess types `nonisolated`.
5. **Performance, Memory & Size Gate**:
   - **CPU**: Event-driven (`DispatchWorkItem`, `NSTrackingArea`, exact-timestamp `TimelineSchedule`, sleep/lock observers) over polling. Never mutate `@Published` at 1 Hz on stores observed by `NotchShellView` (use one-shot `DispatchWorkItem` + leaf `TimelineView` gated on active display). Offload continuous static rotations to GPU CoreAnimation (`CALayer`), keep Mini Notch artwork static, avoid `Animatable` / `number ++` counting animations in Timers or Hydration, and guard global `NSEvent` monitors with fast coordinate/pasteboard checks (uninstalled when disabled or locked).
   - **RAM**: Lazy-init secondary controllers (`SPUStandardUpdaterController`, `MirrorCameraManager`, Pop-Out & Fullscreen windows) and non-background data (`TeleprompterManager` via `activeSurfaceIDs`); defer startup disk-cleanup tasks by `8–10s`. Spill large payloads to disk (`ClipboardImages/`, `ClipboardTexts/` > `2 KB` with `0700`/`0600`). Evict heavy buffers on collapse/close (`contentView = nil`, `fullArtwork = nil`, `NSCache` clear, script unload, and suspend `/usr/bin/perl` stream on sleep/lock/hidden).
   - **Size**: `HelloNotch/` uses synchronized Xcode folder membership — never place unused fonts, raw design files, or dead assets inside `HelloNotch/` (keep source assets in root `assets/`). Prefer SF Symbols / vector `CGPath`, losslessly compress all PNGs, keep `ASSETCATALOG_COMPILER_INCLUDE_ALL_APPICON_ASSETS = NO`, and never add new third-party dependencies without explicit approval.
6. **UI, UX & Copy**:
   - **Design Reference**: Read [DESIGN.md](DESIGN.md) before creating or modifying UI views, notch layouts, or Preferences screens.
   - **Global Components & Feedback**: Reuse `NotchAccentPalette` (adaptive Dark/Light contrast), `NotchLiquidGlassSurface`, `NotchAlertBanner`, `NotchNativeAlert`, `HoverCapsuleButtonStyle`, `HoverCircleIconButtonStyle`, and `.pointerOnHover()`.
   - **Layout, Typography & Copy**: 100% English in-app UI copy and mobile web uploader copy; use `.monospacedDigit()` for live numbers, and follow the standard Preferences section order (`Module` → core controls → `Alerts & Display` → `Glow Effects`) with `spring(response: 0.28, dampingFraction: 0.90)` disclosure animations.
7. **Storage & Signing**: Enforce `0700` on local data directories and `0600` on written files. Keep `com.apple.security.cs.disable-library-validation = true` while ad-hoc signed so `Sparkle.framework` and `MediaRemoteAdapter.framework` load under Hardened Runtime.
8. **Auto-Sync Docs on Build/Release**: Whenever the user asks to **build** or **release**, inspect `git diff` since the last release tag and update each affected `.md` file strictly within its scope (see the Sync Matrix in [RELEASE.md](RELEASE.md)).
