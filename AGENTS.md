# Hello Notch — Agent Instructions

Concise index and non-negotiable rules for working in **Hello Notch** (`macOS 15.6+`, SwiftUI, Universal Binary `arm64` & `x86_64`). Read the linked files on demand for the task you are working on.

## Documentation Map

| File | When to Read |
| :--- | :--- |
| [PRD.md](PRD.md) | Product goals, non-goals, and functional requirements (all 10 modules). |
| [DESIGN.md](DESIGN.md) | Notch geometry, theme/Liquid Glass tokens, glow rules, UI specs, and Preferences layout. |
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
5. **Performance**: Event-driven (`DispatchWorkItem`, `NSTrackingArea`, sleep/lock observers) over polling. No `Animatable` / `number ++` counting animations in Timers or Hydration. Release `NSHostingView` on window close (`contentView = nil`).
6. **UI & Copy**: 100% English in-app UI copy and mobile web uploader copy. Reuse global components (`NotchAccentPalette`, `NotchNativeAlert`, `HoverCapsuleButtonStyle`, `HoverCircleIconButtonStyle`, `NotchLiquidGlassSurface`).
7. **Storage & Signing**: Enforce `0700` on local data directories and `0600` on written files. Keep `com.apple.security.cs.disable-library-validation = true` while ad-hoc signed so `Sparkle.framework` and `MediaRemoteAdapter.framework` load under Hardened Runtime.
8. **Auto-Sync Docs on Build/Release**: Whenever the user asks to **build** or **release**, inspect `git diff` since the last release tag and update each affected `.md` file strictly within its scope (see the Sync Matrix in [RELEASE.md](RELEASE.md)).
