# Hello Notch Build & Release Rules

Whenever a build or release is explicitly requested in the prompt, follow the matching workflow below.

> **Important**:
> - **Debug Build** (Section 1) may be run as a quick compile check after adding features or UI adjustments.
> - **Release Build & Packaging** (Section 2), **Draft Release Metadata**, and **Git Commit & Tag** drafts must **only** be performed/output when the user explicitly asks to **build** or **release** in the prompt.

## 1. Debug Build (Quick Verification)
1. **Check changes**: Verify `git status` and confirm any new Swift files are included in the Xcode target.
2. **Compile Debug**:
   ```bash
   xcodebuild -project HelloNotch.xcodeproj -scheme HelloNotch -configuration Debug build CODE_SIGNING_ALLOWED=NO
   ```
3. **Verify result**: Confirm `** BUILD SUCCEEDED **` with zero compiler warnings or errors on modified files.
4. **Output Release & Git Metadata (only when build is explicitly requested)**:
   - **Release Metadata**: draft `Release version`, `Release title`, and a professional Markdown **Release note** (see format in Section 2, step 7).
   - **Git Commit & Tag**: draft `Title summary`, `Description update`, and matching `git tag vX.Y.Z`.

## 2. Release Build & Packaging
1. **Pre-flight version check**:
   - Bump `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in Xcode project settings.
2. **Update documentation & `appcast.xml`**:
   - Update `README.md` (version badge, new features, changes, and screenshots/banners if relevant).
   - Update `prd.md` (reflect newly implemented features, updated specs, or phase completion).
   - Update `appcast.xml` to match `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` (`<title>`, `<sparkle:version>`, `<sparkle:shortVersionString>`, `<enclosure url>`, `<description>`, `<pubDate>`), and always sign the freshly built `~/Desktop/HelloNotch.zip` with Sparkle's `sign_update` so `sparkle:edSignature` and `length` stay in sync before publishing.
3. **Build & Package DMG + ZIP (Apple Silicon `arm64` & Intel `x86_64`)**:
   ```bash
   zsh scripts/build_dmg.sh
   ```
   - Must support **both Apple Silicon (`arm64`) and Intel (`x86_64`)** Macs (e.g., Universal binary with `ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO`, or separate `arm64` and `x86_64` release artifacts).
   - Builds Release (`-Osize`, stripped binary, Hardened Runtime), verifies architectures (`lipo -info`) and code signature (`codesign --verify --deep --strict`), packages `ULFO` (`LZFSE`) `HelloNotch.dmg` and Sparkle-ready `HelloNotch.zip` (`ditto -c -k --sequesterRsrc --keepParent`), and generates SHA-256 checksums for all outputs.
   - **DMG `.DS_Store` & Custom Volume Icon Rules**:
     - Always mount the writable DMG **without** `-nobrowse` and style it via `make new Finder window to ((POSIX file "/Volumes/Hello Notch") as alias)` so Finder reliably writes `icvp`, `bwsp`, and `Iloc` records into `.DS_Store`.
     - Use a multi-page HiDPI TIFF (`.background/background.tiff`, `600×380` `@1x` + `1200×760` `@2x` via `/usr/bin/tiffutil -cathidpicheck`) so Finder keeps `scrollPosition = (0, 0)`.
     - Always copy `.VolumeIcon.icns` and apply `xcrun SetFile -c icnC` / `-a V` / `-a C` **after** Finder closes the window so Finder never strips the custom volume icon.
     - Keep the automated Python `.DS_Store` check in `scripts/build_dmg.sh` passing (`backgroundType == 2`, `arrangeBy == "none"`, `iconSize == 124.0`, `Iloc >= 2`, `scroll == (0, 0)`, toolbar/status bar/sidebar hidden).
4. **Verify output**:
   - Confirm `~/Desktop/HelloNotch.dmg`, `~/Desktop/HelloNotch.dmg.sha256`, `~/Desktop/HelloNotch.zip`, and `~/Desktop/HelloNotch.zip.sha256` exist (plus per-architecture variants if built separately).
   - Verify binary architectures include both **`arm64`** and **`x86_64`**, confirm the packaged DMG retains `.DS_Store` layout + custom volume icon attribute `C` (`xcrun GetFileInfo`), and report checksums & file sizes.
5. **Cleanup temporary release artifacts**:
   - Remove temporary release artifacts (`/tmp/HelloNotchRelease`, `/tmp/HelloNotch-rw.dmg`, `/tmp/HelloNotchDMG`, `/tmp/HelloNotchVolumeIcon.icns`).
   - Do **not** delete `~/Library/Developer/Xcode/DerivedData/HelloNotch-*` so Xcode keeps the cached **Sparkle** Swift Package checkout (avoids `Missing package product 'Sparkle'` when reopening Xcode).
6. **Sparkle 2 `appcast.xml` (when publishing to GitHub Releases)**:
   - Sign `~/Desktop/HelloNotch.zip` with Sparkle's `sign_update` (EdDSA private key) and update `appcast.xml` (`url`, `sparkle:edSignature`, `length`, `sparkle:version`, `sparkle:shortVersionString`, `pubDate`).
7. **Release Metadata (draft for GitHub Release)**:
   - **Release version**: e.g. `v1.0.0`
   - **Release title**: `Hello Notch vX.Y.Z` (e.g. `Hello Notch v1.0.0`)
   - **Release note**: a polished, copy-paste-ready Markdown (`.md`) GitHub Release note featuring:
     - **Big Title (`# Hello Notch vX.Y.Z`)** with a short bold tagline and concise release overview (version, build, macOS requirement).
     - **Categorized Highlights** (`## ✨ What’s New / Included`, `## 🛠 Improvements`, `## 🐛 Fixes` — include only applicable sections with clear, scannable bullet points).
     - **Privacy & Security** summary (offline-first, permissions, Hardened Runtime, Sparkle 2 note).
     - **Installation & First Launch** instructions (`.dmg` drag-to-Applications + Gatekeeper `xattr -cr` note for ad-hoc builds).
     - **Checksum & Build Info** (`Version`, `Build`, `Requirements`, `Format`, file size, and exact `SHA-256` checksum from `HelloNotch.dmg.sha256`).
8. **Git Commit & Tag (draft/message format)**:
   - **Title summary**: concise single-line summary (e.g. `feat: Phase 9 upgrades across Dropzone, Clipboard, Timers, Caffeine, and Mirror`)
   - **Description update**: bulleted breakdown of what changed per module/file
   - **Git tag**: create a version tag matching the release (e.g. `git tag v1.0.4`) after committing so releases are easy to track or roll back.

## 3. Architecture & Security Invariants
- **Event-Driven Over Polling**: Prefer `DispatchWorkItem`, `NSWorkspace` sleep/wake observers, `DistributedNotificationCenter` lock/unlock observers, and `NSTrackingArea` (`NotchHoverSensorView`) over repeating `Timer` polling or permanent global `mouseMoved` monitors.
- **Local Storage Permissions**: Keep `~/Library/Application Support/Hello Notch` and `ClipboardImages/` at `0700`, and JSON/thumbnail files at `0600` on both creation and startup.
- **CLI & Pasteboard Safety**: Always pass `"--"` before user file paths in `/usr/bin/zip` and validate readability/symlinks; keep pasteboard size bounds (`256 KB` text / `48 MB` raw image) and BiDi/control-character URL filtering intact.
- **Code Signing / Library Validation**: Keep `com.apple.security.cs.disable-library-validation = true` in `HelloNotch.entitlements` while distributing with ad-hoc signing so `Sparkle.framework` loads under Hardened Runtime; remove it only after migrating to a `Developer ID Application` certificate.
