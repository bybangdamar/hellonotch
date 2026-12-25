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
2. **Update documentation**:
   - Update `README.md` (version badge, new features, changes, and screenshots/banners if relevant).
   - Update `prd.md` (reflect newly implemented features, updated specs, or phase completion).
3. **Build & Package DMG + ZIP**:
   ```bash
   zsh scripts/build_dmg.sh
   ```
   - Builds Release (`-Osize`, stripped binary, Hardened Runtime), verifies code signature (`codesign --verify --deep --strict`), packages `ULFO` (`LZFSE`) `HelloNotch.dmg` and Sparkle-ready `HelloNotch.zip` (`ditto -c -k --sequesterRsrc --keepParent`), and generates SHA-256 checksums for both.
4. **Verify output**:
   - Confirm `~/Desktop/HelloNotch.dmg`, `~/Desktop/HelloNotch.dmg.sha256`, `~/Desktop/HelloNotch.zip`, and `~/Desktop/HelloNotch.zip.sha256` exist and report their checksums & file sizes.
5. **Cleanup DerivedData & build cache**:
   - Remove unused Hello Notch DerivedData folders (`~/Library/Developer/Xcode/DerivedData/HelloNotch-*`) and temporary release artifacts (`/tmp/HelloNotchRelease`, `/tmp/HelloNotch-rw.dmg`).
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
