# Hello Notch

**Hello Notch** turns your MacBook’s notch into a fast, lightweight, and customizable productivity hub — right from the top of your screen.

![macOS 15.6+](https://img.shields.io/badge/macOS-15.6%2B-black?logo=apple)
![Version](https://img.shields.io/badge/version-1.0.0-blue)
![Offline First](https://img.shields.io/badge/privacy-offline--first-green)
![Updates](https://img.shields.io/badge/updates-Sparkle%202-orange)

![Hello Notch — 9 Modular Tools for Your MacBook's Notch](assets/hellonotch-banner.jpg)

---

## Features (9 Modular Tools)

The navigation bar splits dynamically around your MacBook’s physical notch and supports **cross-side drag-and-drop reordering** (`Settings` pinned right).

### Left Side (Default)
- **Dropzone (Shelf & AirDrop)** — Stage files via drag-and-drop (Copy/Move), share instantly via AirDrop, compress staged files into a timestamped `.zip` archive with one click (`Zip`), press **`Space`** to preview with native **Quick Look** (`Esc` to close), configure per-module **Auto-Clean** (`Never`, `1h`, `24h`, `On Quit`), and hover to remove staged items.
- **Clipboard** — Local clipboard history with category filters (`All`, `Text`, `Link`, `Image`, `Doc`), List/Grid views, configurable retention limits (`10–50` items), per-module **Auto-Clean** (always preserves pinned items), automatic **JSON Prettify** on copy, offline on-device **Apple Vision OCR & QR/Barcode scanner** (`OCR` button on image rows — auto-detects QR/barcodes before falling back to text OCR, categorizing URLs as `Link`), and **Clear All** that preserves pinned items.
- **Timers** — Three symmetrical modes in one module:
  - **Pomodoro** with Work/Break cycles, Work presets (`25m–60m` + custom `1–999m`), Break presets (`5m–20m` + custom), inline **Time to break** duration picker (`chair.lounge` orange accent), **Stop** control, and auto-return to Work mode after Break ends.
  - **Timer** countdown with millisecond display (shown after start) and custom `MMM:SS` input.
  - **Stopwatch** with low-CPU elapsed tracking, millisecond display (after start), scrollable laps, and compact one-click **Copy Laps** icon export.
- **Prayer Times** — **100% offline** astronomical calculation (no GPS/Location permission) supporting **Kemenag RI**, **MWL**, **ISNA**, and **Umm al-Qura**, with a searchable bundled Indonesian city picker (**243 Kota/Kabupaten across 38 provinces**), manual coordinate fallback, live `HH:mm:ss` countdown, and time-proportional solar arc. Collapsed notch display can be limited to **`10m`**, **`30m`**, or **`60m`** before the next prayer.
- **Hydration** — Daily water goal tracker with active hours, quick interval selector (`15m–90m`), automatic pause once the daily goal is reached, and gentle reminder banners with `+ Drink`.

### Right Side (Default)
- **Teleprompter** — Multi-script manager (local JSON persistence, pin/unpin, inline add/edit, `Clear Unpinned`) with 10 standard **WPM** steps (`80–240 WPM`), 10 **Font Size** levels (`12–36 pt`), manual `↑`/`↓` keyboard nudging, `Space` play/pause, centered eye-line highlight, and a floating always-on-top **Pop Out** window with synced controls and saving.
- **Mirror** — Strictly **on-demand** smooth camera preview (never auto-starts) with camera selector dropdown, horizontal flip, one-click **photo capture** (`camera.fill`) with **Scale Bounce + Flash** animation that copies to clipboard and auto-saves PNG to `~/Pictures/Hello Notch/`, floating **Pop Out** window, and a dedicated **Camera Required** permission prompt.
- **Caffeine** — Native `IOKit.pwr_mgt` Keep Awake utility (zero extra permissions) with quick duration presets (`15m`, `30m`, `1h`, `2h`, custom `1–999m`), **Auto-disable on low battery** referencing the Battery module's Low Battery threshold, live collapsed countdown, and completion alert.
- **Battery** — Event-driven `IOKit.ps` battery monitor with a 24-segment radial ring, full-width **Power Draw** Line Gradient Chart (`Peak` • `Avg`), `Cycles` & `Power` cards, integrated **Bluetooth device battery** bars (AirPods, mice, keyboards, trackpads), threshold-scaled time estimates, and smart Low Battery / Charge Limit alerts. Color rules automatically adapt (`< 5%` Red, `<= Low` Low Glow preset, `> Low` Full Glow preset).

---

## Customization & Polish

- **Compact Collapsed Notch**: Icon only on the left, detail value only on the right, dynamically sized to fit your physical notch height. Clicking an active glow reminder opens its module directly; otherwise, reopening restores your **last active tab**.
- **Appearance & Motion**: `Dark Solid` or `Adaptive Glass` skin modes, `Compact` or `Spacious` sizes, 5 open animation presets with 10-step duration control, border toggle, and animated breathing shadow glow.
- **Curated Glow Presets & Auto-Dismiss**: Choose from 8 built-in glow colors and set **Maximum Glow Time** (`5m`, `10m`, `15m`, `20m`) per module for **Battery**, **Timers**, **Prayer Times**, **Hydration**, and **Caffeine**.
- **Native macOS UX & Permissions Hub**: Unified `Permissions` tab, compact inline module permission cards, pointer cursor across Preferences controls, native segmented pickers, and native macOS `.alert` confirmation dialogs.

---

## Privacy & Permissions

- **Zero telemetry**, zero analytics, and zero cloud accounts.
- All workspace features run **100% offline** locally on your Mac.
- **Permissions used**:
  - **Camera**: Strictly on-demand when you explicitly start Mirror.
  - **Outgoing Network**: Used solely for optional GitHub Releases update checks via **Sparkle 2** (`2.11.1`, the only third-party dependency).
  - **Location**: Not used / disabled.
  - **Accessibility**: Not used / not required.

---

## Requirements

- **macOS 15.6** or later
- **Xcode 16+** (to build from source)

---

## Installation (First Launch)

Because Hello Notch is distributed with **ad-hoc signing** for free GitHub Releases:

1. Download the latest `.dmg` or `.zip` from [GitHub Releases](https://github.com/bybangdamar/hellonotch/releases).
2. Drag **`Hello Notch.app`** into **`/Applications`**.
3. If macOS displays a Gatekeeper warning on first launch:
   - Open **System Settings → Privacy & Security → Open Anyway**, or
   - Run the following command in Terminal:
     ```bash
     xattr -cr "/Applications/Hello Notch.app"
     ```

---

## Build & Package DMG

Clone the repository and open `HelloNotch.xcodeproj` in Xcode, or build a signed Release DMG directly from Terminal:

```bash
cd /path/to/hellonotch
zsh scripts/build_dmg.sh
```

The script builds Hello Notch in **Release** mode (`-Osize`, binary stripping, **Hardened Runtime**), verifies code signatures (`codesign --verify --deep --strict`), styles and compresses the disk image using **`ULFO` (`LZFSE`)**, signs the `.dmg`, and generates a SHA-256 checksum:

- `~/Desktop/HelloNotch.dmg`
- `~/Desktop/HelloNotch.dmg.sha256`

> **Sparkle 2 Releases**: Before uploading a new release `.zip` to GitHub Releases, sign it with your EdDSA private key using Sparkle’s `sign_update` tool and update `appcast.xml` as usual.

> **Note for public distribution**: Ad-hoc signing works for free GitHub Releases distribution (see First Launch above). To remove macOS Gatekeeper warnings automatically, sign with a **Developer ID Application** certificate and notarize via `notarytool`.

---

## Documentation

- [Design Specification (`design.md`)](design.md)
- [Product Requirements Document (`prd.md`)](prd.md)

---

## Credits & License

- **Updates**: Powered by [Sparkle 2](https://github.com/sparkle-project/Sparkle) (`2.11.1`) — licensed under the **MIT License**.
- **License**: Hello Notch is released under the terms in [LICENSE](LICENSE).

---

## Support & Feedback

- **Report Bug / Feature Request**: [GitHub Issues](https://github.com/bybangdamar/hellonotch/issues)
- **Repository**: [github.com/bybangdamar/hellonotch](https://github.com/bybangdamar/hellonotch)
- Got an idea for Hello Notch? Say hi to **@bybangdamar** on [TikTok](https://www.tiktok.com/@bybangdamar), [Instagram](https://www.instagram.com/bybangdamar), and [YouTube](https://www.youtube.com/@bybangdamar).
