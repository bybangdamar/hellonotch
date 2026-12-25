# NotchZone Build & Release Rules

Whenever a build or release is requested in this repository, follow the matching workflow below.

## 1. Debug Build (Quick Verification)
1. **Check changes**: Verify `git status` and confirm any new Swift files are included in the Xcode target.
2. **Compile Debug**:
   ```bash
   xcodebuild -project NotchZone.xcodeproj -scheme NotchZone -configuration Debug build CODE_SIGNING_ALLOWED=NO
   ```
3. **Verify result**: Confirm `** BUILD SUCCEEDED **` with zero compiler warnings or errors on modified files.
4. **Output Release & Git Metadata (always include after build)**:
   - **Release Metadata**: draft `Release version`, `Release title`, and `Release note`.
   - **Git Commit & Tag**: draft `Title summary`, `Description update`, and matching `git tag vX.Y.Z`.

## 2. Release Build & Packaging
1. **Pre-flight version check**:
   - Bump `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in Xcode project settings.
2. **Update documentation**:
   - Update `README.md` (version badge, new features, changes, and screenshots/banners if relevant).
   - Update `prd.md` (reflect newly implemented features, updated specs, or phase completion).
3. **Build & Package DMG**:
   ```bash
   zsh scripts/build_dmg.sh
   ```
   - Builds Release (`-Osize`, stripped binary, Hardened Runtime), verifies code signature (`codesign --verify --deep --strict`), packages `ULFO` (`LZFSE`) DMG, and generates SHA-256 checksum.
4. **Verify output**:
   - Confirm `~/Desktop/NotchZone.dmg` and `~/Desktop/NotchZone.dmg.sha256` exist and report the checksum & file size.
5. **Cleanup DerivedData & build cache**:
   - Remove unused NotchZone DerivedData folders (`~/Library/Developer/Xcode/DerivedData/NotchZone-*`) and temporary release artifacts (`/tmp/NotchZoneRelease`, `/tmp/NotchZone-rw.dmg`).
6. **Sparkle 2 archive & `appcast.xml` (when publishing to GitHub Releases)**:
   - Create `NotchZone.zip` from the exact same Release `NotchZone.app` before cleanup (or from the packaged app), sign it with Sparkle's `sign_update` (EdDSA private key), and update `appcast.xml` (`url`, `sparkle:edSignature`, `length`, `sparkle:version`, `sparkle:shortVersionString`, `pubDate`).
7. **Release Metadata (draft for GitHub Release)**:
   - **Release version**: e.g. `v1.0.4`
   - **Release title**: `NotchZone vX.Y.Z` (e.g. `NotchZone v1.0.4`)
   - **Release note**: concise Markdown (`.md`) bullet list of added features, improvements, and fixes (ready to copy-paste into GitHub Release)
8. **Git Commit & Tag (draft/message format)**:
   - **Title summary**: concise single-line summary (e.g. `feat: Phase 9 upgrades across Dropzone, Clipboard, Timers, Caffeine, and Mirror`)
   - **Description update**: bulleted breakdown of what changed per module/file
   - **Git tag**: create a version tag matching the release (e.g. `git tag v1.0.4`) after committing so releases are easy to track or roll back.
