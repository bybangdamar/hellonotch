# Hello Notch — Build, Packaging & Release Guide

> **Important**:
> - **Debug Build** (Section 1) may be run as a quick compile check after adding features or UI adjustments.
> - **Release Build & Packaging** (Section 2), **Draft Release Metadata**, and **Git Commit & Tag** drafts must **only** be performed/output when the user explicitly asks to **build** or **release** in the prompt.

---

## 1. Debug Build (Quick Verification)

1. Check `git status` and confirm any new Swift files inside `HelloNotch/` are compiled (folder membership auto-discovers files in `HelloNotch.xcodeproj/project.xcproj`).
2. Compile Debug:
   ```bash
   xcodebuild -project HelloNotch.xcodeproj -scheme HelloNotch -configuration Debug build CODE_SIGNING_ALLOWED=NO
   ```
   For Universal compile checks (e.g., when changing frameworks/networking):
   ```bash
   xcodebuild -project HelloNotch.xcodeproj -scheme HelloNotch -configuration Debug build CODE_SIGNING_ALLOWED=NO ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO
   ```
3. Confirm `** BUILD SUCCEEDED **` with zero warnings or errors on modified files.

---

## 2. Release Build & Packaging

1. **Bump Version**:
   - Update `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `HelloNotch.xcodeproj/project.xcproj`.
2. **Sync Documentation & `appcast.xml` (Required on Every Release)**:
   Run `git status` and `git log --oneline <last-tag>..HEAD` (plus `git diff --stat <last-tag>..HEAD`) to catch every change shipped since the previous release, then update each `.md` strictly within its ownership:

   | File | Update When |
   | :--- | :--- |
   | `CHANGELOG.md` | **Always** — move `Unreleased` entries under the new `## vX.Y.Z (Build N) — YYYY-MM-DD`. |
   | `README.md` | **Always** (version badge), plus whenever user-facing features, install steps, or module counts change. |
   | `PRD.md` | **Always** (header version/build + Sparkle URL), plus whenever functional requirements or module order change. |
   | `DESIGN.md` | Only when UI layout, tokens, notch styles, glow rules, or Preferences structure change. |
   | `ENGINEERING.md` | Only when folder structure, concurrency rules, CPU/RAM optimizations, or reusable components change. |
   | `SECURITY.md` | Only when `Info.plist` permissions, entitlements, storage rules, network endpoints, or hardening checks change. |
   | `AGENTS.md` | Only when a new top-level non-negotiable rule or doc file is added (keep concise). |
   | `RELEASE.md` | Only when packaging, signing, `.DS_Store`, or Sparkle release steps change. |

   Update `appcast.xml` (`<title>`, `<sparkle:version>`, `<sparkle:shortVersionString>`, `<enclosure url>`, `<description>`, `<pubDate>`).
3. **Build & Package DMG + ZIP (Universal `arm64` & `x86_64`)**:
   ```bash
   zsh scripts/build_dmg.sh
   ```
   - Builds Release (`-Osize`, stripped binary, Hardened Runtime).
   - Verifies Universal architectures (`lipo -info`), deep strict signature (`codesign --verify --deep --strict`), and bundled `Contents/Resources` whitelist (fails if unexpected fonts/raw assets leak into `.app`).
   - Packages `ULFO` (`LZFSE`) `~/Desktop/HelloNotch.dmg`, Sparkle-ready `~/Desktop/HelloNotch.zip`, and `.sha256` checksums, printing archive sizes and warning if DMG `> 8.5 MB` or ZIP `> 7.5 MB`.
   - Prints Sparkle `sign_update` output (`sparkle:edSignature` + `length`) — update `appcast.xml` with the fresh signature before publishing.
4. **Verify Outputs**:
   - Confirm `~/Desktop/HelloNotch.dmg`, `.dmg.sha256`, `HelloNotch.zip`, `.zip.sha256` exist.
   - Confirm `.DS_Store` layout verification passed and custom volume icon flag `C` is intact.
5. **Cleanup Temporary Artifacts**:
   - Remove `/tmp/HelloNotchRelease`, `/tmp/HelloNotch-rw.dmg`, `/tmp/HelloNotchDMG`, `/tmp/HelloNotchVolumeIcon.icns`.
   - Do **not** delete `~/Library/Developer/Xcode/DerivedData/HelloNotch-*` (preserves cached Sparkle checkout).

---

## 3. DMG Installer Design & `.DS_Store` Rules

- **Window & Chrome**: `600×380` content area (`{240, 180, 840, 588}` bounds), toolbar / status bar / sidebar / path bar hidden.
- **HiDPI Background (`.background/background.tiff`)**: Multi-page TIFF (`600×380` `@1x` + `1200×760` `@2x` via `/usr/bin/tiffutil -cathidpicheck`) so Finder keeps `scrollPosition = (0, 0)`.
- **Icons & Flow**: `Applications` alias left (`{170, 210}`), bold blue arrow center, `Hello Notch.app` right (`{430, 210}`), `iconSize = 124.0`, `arrangeBy = none`.
- **Finder Commit Rules**:
  - Mount writable DMG **without** `-nobrowse` and style via `make new Finder window to ((POSIX file "/Volumes/Hello Notch") as alias)`.
  - Copy `.VolumeIcon.icns` and apply `xcrun SetFile -c icnC` / `-a V` / `-a C` **after** Finder closes the window so Finder never strips the custom volume icon.
  - Keep the automated Python `.DS_Store` check in `scripts/build_dmg.sh` passing (`backgroundType == 2`, `arrangeBy == "none"`, `iconSize == 124.0`, `Iloc >= 2`, `scroll == (0, 0)`).

---

## 4. Draft Release Metadata Format

Output when a build/release is explicitly requested:
- **Release version**: `vX.Y.Z`
- **Release title**: `Hello Notch vX.Y.Z`
- **Release note** (copy-paste-ready Markdown):
  - `# Hello Notch vX.Y.Z` + short bold tagline + version/build/macOS requirement.
  - Categorized highlights (`## ✨ What’s New`, `## 🛠 Improvements`, `## 🐛 Fixes` — only applicable sections).
  - `## 🔒 Privacy & Security` summary.
  - `## 📦 Installation & First Launch` — **always** include both:
    - **Option A — Easiest (via System Settings)**: Open `.dmg` → drag to `Applications` → launch → click **Done** (do NOT click Move to Trash) → **System Settings → Privacy & Security → Open Anyway**.
    - **Option B — Quickest (via Terminal)**: Open `.dmg` → drag to `Applications` → open **Terminal** → `Copy and paste this command in Terminal, then press Enter:` → `xattr -cr "/Applications/Hello Notch.app"` → launch from `Applications`. (Include the `xattr -cr ~/Downloads/HelloNotch.dmg` tip if the `.dmg` itself is blocked.)
  - `## 🔐 Checksum & Build Info` (exact file sizes and SHA-256 checksums).

---

## 5. Git Commit & Tag Format

- **Title summary**: concise single-line Conventional Commit (e.g. `feat: add Scan to Send local Wi-Fi receive in Dropzone (v1.0.7)`).
- **Description update**: bulleted breakdown per module/file.
- **Git tag**: `git tag vX.Y.Z` matching the release version.
