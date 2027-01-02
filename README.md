# Hello Notch

**Hello Notch** turns your MacBook’s notch into a fast, lightweight, and customizable productivity hub — right from the top of your screen.

![macOS 15.6+](https://img.shields.io/badge/macOS-15.6%2B-black?logo=apple)
![Version](https://img.shields.io/badge/version-1.0.10-blue)
![Offline First](https://img.shields.io/badge/privacy-offline--first-green)
![Updates](https://img.shields.io/badge/updates-Sparkle%202-orange)

[![Download Latest Release](https://img.shields.io/badge/Download-Latest%20Release-0A84FF?style=for-the-badge&logo=apple&logoColor=white)](https://github.com/bybangdamar/hellonotch/releases/latest)

![Hello Notch — 10 Modular Tools for Your MacBook's Notch](assets/hellonotch-banner.jpg)

---

## Features (10 Modular Tools)

The navigation bar splits dynamically around your MacBook’s physical notch and supports **cross-side drag-and-drop reordering** (`Settings` pinned right).

### Left Side (Default — 5 Modules)
- **Dropzone (Shelf, AirDrop & Scan to Send)** — Stage files via drag-and-drop (Copy/Move), share instantly via AirDrop, compress staged files into a timestamped `.zip` archive with one click (`Zip`), press **`Space`** to preview with native **Quick Look** (`Esc` to close), configure per-module **Auto-Clean** (`Never`, `1h`, `24h`, `On Quit`), hover to remove staged items, and receive files directly from your phone over local Wi-Fi using **Scan to Send** (`Receive` button, clickable QR zoom window, self-contained mobile uploader with real-time progress, and automatic folder sorting into `~/Documents/Hello Notch/{image,document,music,video,other}/`).
- **Clipboard** — Local clipboard history with category filters (`All`, `Text`, `Link`, `Image`, `Doc`), List/Grid views, configurable retention limits (`10–50` items), automatic **multi-file splitting** (each copied file becomes its own entry, filtering out non-`Image`/`Doc` files like `.mp4`/`.mp3`), per-module **Auto-Clean** (always preserves pinned items), automatic **JSON Prettify** on copy, offline on-device **Apple Vision OCR & QR/Barcode scanner** (`OCR` button on image rows — auto-detects QR/barcodes before falling back to text OCR, categorizing URLs as `Link`), **fade + blur** staggered entrance animation, and **Clear All** that preserves pinned items.
- **Timers** — Three symmetrical modes in one module:
  - **Pomodoro** with Work/Break cycles, Work presets (`25m–60m` + custom `1–999m`), Break presets (`5m–20m` + custom), inline **Time to break** duration picker (`chair.lounge` orange accent), **Stop** control, auto-return to Work mode after Break ends, optional **Work Mode** schedule (`Start`/`End` hours + `Mon–Sun`), **Lunch Break** window (30m-step Start/End with live duration calculation), and **Eye Rest** reminders (centralized alerts & glow, auto-pause on Lunch Break / Break / sleep / lock, compact `Work` & `Eye Rest` header badges hidden during off-hours).
  - **Timer** countdown with millisecond display (shown after start) and custom `MMM:SS` input.
  - **Stopwatch** with low-CPU elapsed tracking, millisecond display (after start), scrollable laps, and compact one-click **Copy Laps** icon export.
- **Prayer Times** — **100% offline** astronomical calculation (no GPS/Location permission) supporting **Kemenag RI**, **MWL**, **ISNA**, and **Umm al-Qura**, with a searchable bundled Indonesian city picker (**514 Kota/Kabupaten across 34 provinces** grouped under sticky province headers), manual coordinate fallback, full-width **smooth bell curve** (`sin²`) with 5 column-aligned prayer nodes, pulsing current-time marker (continues past Isha toward Fajr), inline prev→next progress bar, and live `HH:mm:ss` countdown. Collapsed notch display can be limited to **`10m`**, **`30m`**, or **`60m`** before the next prayer.
- **Hydration** — **Deep Ocean Parallax** redesign with 3 animated wave layers (`10s`/`15s`/`20s`) and **13 rising underwater bubbles** dynamically tinted to the module's glow color, smooth spring water-level transitions, segmented glowing capsule progress bar, active hours, quick interval selector (`15m–120m`), and automatic pause once the daily goal is reached.

### Right Side (Default — 5 Modules + Settings)
- **Music** — Universal media controller powered by bundled **`mediaremote-adapter`** (supports Apple Music, Spotify, YouTube / YouTube Music in Chrome, Safari, Arc, VLC, and more — **zero Automation or Accessibility permissions**). Features a compact **Mini Notch** indicator (album art + live equalizer bars), a clean 3-line **Full Notch** layout with a **rotating vinyl disc** (holds its exact angle and full size on pause), interactive seek bar, transport controls, optional **HD Artwork fallback** (iTunes Search `600×600`), and strictly **opt-in Synced Lyrics (LRCLIB)** with local `LyricsCache/` (`0700`/`0600`), inline preview, and **Fullscreen Sing Mode** (`40%` controls / `60%` auto-following lyrics, `With Lyrics / Without Lyrics` spring toggle, **Reload Lyrics** button, and capsule dropdowns for **Font Size**, **Sync**, and **Speed**).
- **Teleprompter** — Multi-script manager (local JSON persistence, pin/unpin, inline add/edit, `Clear Unpinned`) with 10 standard **WPM** steps (`80–240 WPM`), 10 **Font Size** levels (`12–36 pt`), manual `↑`/`↓` keyboard nudging, `Space` play/pause, centered eye-line highlight, and a floating always-on-top **Pop Out** window with synced controls and saving.
- **Mirror** — Strictly **on-demand** smooth camera preview (never auto-starts) with camera selector dropdown, horizontal flip, one-click **photo capture** (`camera.fill`) with **Scale Bounce + Flash** animation that copies to clipboard and auto-saves PNG to `~/Pictures/Hello Notch/`, floating **Pop Out** window, and a dedicated **Camera Required** permission prompt.
- **Caffeine** — Native `IOKit.pwr_mgt` Keep Awake utility (zero extra permissions) with quick duration presets (`15m`, `30m`, `1h`, `2h`, custom `1–999m`), **Auto-disable on low battery** referencing the Battery module's Low Battery threshold, live collapsed countdown, and completion alert.
- **Battery** — Lightweight event-driven `IOKit.ps` battery monitor focused purely on your Mac's battery: 24-segment radial ring, full-width **Power Draw** Line Gradient Chart (`Peak` • `Avg`), `Cycles` & `Power` cards, threshold-scaled time estimates, and smart Low Battery / Charge Limit alerts. Color rules automatically adapt (`< 5%` Red, `<= Low` Low Glow preset, `> Low` Full Glow preset).

---

## Customization & Polish

- **Compact Collapsed Notch**: Icon only on the left, detail value only on the right, dynamically sized to fit your physical notch height. Clicking an active glow reminder opens its module directly; otherwise, reopening restores your **last active tab**.
- **Multi-Display Support**: Choose **Display Mode** in *Preferences → General* — **`All Displays`**, **`Follow Cursor`** (event-driven `NSTrackingArea`), or **`Primary Display Only`** — plus a **5-second hold** when clicking *Open Hello Notch* from the menu bar and auto-hide on Lock Screen, Sleep, and Shutdown.
- **Appearance & Motion**: Choose from 3 **Notch Styles** (**`Capsule`** floating pill, **`Micro`** 6px fillet, **`Classic`** MacBook concave ears) with visual thumbnail cards, **`Dark` / `Light` / `Auto`** themes, independent **`Frosted Glass`** toggle with 5-step **`Glass Tint`** (`20%–100%`) applied consistently across minimized, preview, and full notch, 5-step **`Notch Height`** slider (`-4px` to `0px`, previewing the single-row module bar only), **Hello Intro** with adaptive light/dark ink and pulsing glow followed by a 3-second menu preview peek, 5 open animation presets, and smooth morphing/counting animations across modules.
- **Background-Only Mode (`Show in Notch Bar`)**: Keep **Music**, **Prayer Times**, **Hydration**, **Battery**, and **Clipboard** running in the background while hiding their icons from the notch bar (with smooth 5-second glow highlight hide/show animations and live **Menu Order** preview).
- **Preferences Redesign**: Modern **Accent Line Indicator** sidebar, **License** moved inside **About** as a sheet (with `×` close button), refreshed **About** page with inline update status (**Checking...**, **You're up to date**, **Update available**), **Request a Feature** GitHub link, and custom social icons, plus standard macOS window stacking when reopening Preferences from the notch.
- **Custom Menu Bar Icon & Window Centering**: Uses the custom `MenuBarIcon` template (`assets/menubar.svg`), and Preferences, Teleprompter Pop Out, and Mirror Pop Out windows always open centered on the active screen.
- **Global Glow Animation & Auto-Dismiss**: Choose from 5 global glow animation styles (**`Pulse / Breathe`**, **`Orbit / Border Sweep`** with asymmetric rotating outer glow & contour stroke, **`Dual Ripple`**, **`Edge Wave / Shimmer`** sweeping right-to-left, and **`Static Glow`**) with a **5-second live preview** when changed in *Preferences → General*, **11 glow color presets** (including **`Tosca`**, **`Light`**, and **`Dark`**), and a unified global **Maximum Glow Time** (`1m–30m`).
- **Native macOS UX & Permissions Hub**: Unified `Permissions` tab, compact inline module permission cards, pointer cursor across Preferences controls, native segmented pickers, and native macOS `.alert` confirmation dialogs.

---

## Privacy & Permissions

- **Zero telemetry**, zero analytics, and zero cloud accounts.
- All workspace features run **100% offline** locally on your Mac.
- **Efficiency & Hardening**: Native `NSTrackingArea` zero-wakeup hover sensor, two-phase compact `NSPanel` backing store when idle, event-driven `DispatchWorkItem` scheduling (Hydration, Prayer Times, Eye Rest), on-demand `indonesia_cities.json` loading, `ImageIO` thumbnail downsampling (zero idle RAM cache), `0700` / `0600` owner-only local storage permissions, pasteboard size caps, BiDi/control-character URL filtering, and POSIX `"--"` + symlink guards for `/usr/bin/zip`.
- **Permissions used**:
  - **Camera**: Strictly on-demand when you explicitly start Mirror.
  - **Local Network**: Strictly on-demand when you explicitly start a **Scan to Send** session in Dropzone.
  - **Outgoing Network**: Used solely for optional GitHub Releases update checks via **Sparkle 2** (`2.11.1`, the only third-party dependency), plus strictly opt-in **Synced Lyrics (LRCLIB)** and **HD Artwork fallback (iTunes Search)** when explicitly enabled by the user.
  - **Location**: Not used / disabled.
  - **Accessibility**: Not used / not required.

---

## Requirements

- **macOS 15.6** or later
- **Xcode 16+** (to build from source)

---

## Installation (First Launch)

> **Why does macOS show a "Move to Trash" / "damaged" or "cannot be verified" warning?**  
> Hello Notch is free and distributed via GitHub Releases with **ad-hoc signing** (without a paid Apple Developer ID notarization certificate). This is completely safe — macOS Gatekeeper just asks for one-time manual approval on first launch.

### Option A — Easiest (via System Settings)
1. Download the latest `HelloNotch.dmg` from [GitHub Releases (Latest)](https://github.com/bybangdamar/hellonotch/releases/latest).
2. Double-click **`HelloNotch.dmg`** and drag **`Hello Notch.app`** into the **`Applications`** folder.
3. Open **`Hello Notch`** from your **`Applications`** folder.
4. When macOS displays a warning popup (with **Done** / **Move to Trash** — **do NOT click Move to Trash**), click **Done**.
5. Open **System Settings → Privacy & Security**, scroll down to the **Security** section, and click **Open Anyway** next to *"Hello Notch" was blocked*.
6. Confirm by clicking **Open** (and enter your Mac password/Touch ID if prompted). You only need to do this once!

### Option B — Quickest (via Terminal)
If macOS keeps blocking the app or says it is *"damaged and can't be opened"*:
1. Double-click **`HelloNotch.dmg`** and drag **`Hello Notch.app`** into **`Applications`**.
2. Open **Terminal** (`Cmd + Space`, type `Terminal`, press `Enter`).
3. Copy and paste this command in **Terminal**, then press `Enter`:
   ```bash
   xattr -cr "/Applications/Hello Notch.app"
   ```
4. Launch **`Hello Notch`** from your **`Applications`** folder (or Spotlight).

> **Tip**: If the `.dmg` file itself is blocked when you try to open it, run `xattr -cr ~/Downloads/HelloNotch.dmg` in Terminal, then double-click it again and drag **`Hello Notch.app`** to **`Applications`**.

---

## Build & Package DMG

Clone the repository and open `HelloNotch.xcodeproj` in Xcode, or build a signed Release DMG directly from Terminal:

```bash
cd /path/to/hellonotch
zsh scripts/build_dmg.sh
```

The script builds Hello Notch in **Release** mode (`-Osize`, binary stripping, **Hardened Runtime**), targets both **Apple Silicon (`arm64`)** and **Intel (`x86_64`)** Macs, verifies code signatures (`codesign --verify --deep --strict`), styles and compresses the disk image using **`ULFO` (`LZFSE`)**, creates the Sparkle-ready `.zip` archive, and generates SHA-256 checksums:

- `~/Desktop/HelloNotch.dmg` & `~/Desktop/HelloNotch.dmg.sha256`
- `~/Desktop/HelloNotch.zip` & `~/Desktop/HelloNotch.zip.sha256`

> **Sparkle 2 Releases**: Before uploading a new release `.zip` to GitHub Releases, sign it with your EdDSA private key using Sparkle’s `sign_update` tool and update `appcast.xml` as usual.

> **Note for public distribution**: Ad-hoc signing works for free GitHub Releases distribution (see First Launch above). To remove macOS Gatekeeper warnings automatically, sign with a **Developer ID Application** certificate and notarize via `notarytool`.

---

## Documentation

- [Design Specification (`DESIGN.md`)](DESIGN.md)
- [Product Requirements Document (`PRD.md`)](PRD.md)
- [Changelog (`CHANGELOG.md`)](CHANGELOG.md)
- [Engineering Guide (`ENGINEERING.md`)](ENGINEERING.md)
- [Security & Privacy (`SECURITY.md`)](SECURITY.md)
- [Release & Packaging (`RELEASE.md`)](RELEASE.md)

---

## Credits & License

- **Updates**: Powered by [Sparkle 2](https://github.com/sparkle-project/Sparkle) (`2.11.1`) — licensed under the **MIT License**.
- **License**: Hello Notch is released under the terms in [LICENSE](LICENSE).

---

## Support & Feedback

- **Report Bug / Feature Request**: [GitHub Issues](https://github.com/bybangdamar/hellonotch/issues)
- **Repository**: [github.com/bybangdamar/hellonotch](https://github.com/bybangdamar/hellonotch)
- Enjoying Hello Notch? Get more useful apps at **@bybangdamar** on [TikTok](https://www.tiktok.com/@bybangdamar), [Instagram](https://www.instagram.com/bybangdamar), and [YouTube](https://www.youtube.com/@bybangdamar).
