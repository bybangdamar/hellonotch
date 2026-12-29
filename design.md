# Hello Notch — Design Specification

## 1. Design Philosophy

Hello Notch transforms the MacBook camera notch into a native, calm, and high-utility workspace hub. The visual language follows three core principles:

- **Native Harmony**: Seamless integration with the physical notch bezel using concave top ears, dark-first surfaces, and native macOS `.alert` confirmations and segmented pickers.
- **Glanceable & Minimal**: Collapsed state shows only essential micro-status (icon left, value right); expanded state presents clean bento-style cards with strong typographic hierarchy and zero clutter.
- **Intentional Motion & Low Overhead**: All animations respond smoothly to user interaction, while timers, camera preview, and battery monitoring avoid heavy idle polling.

---

## 2. Shell Geometry & Layout

### 2.1 Notch Shape (`NotchShape`) & Styles (`NotchShapeTheme`)
- **Expanded**:
  - Physical notch Macs (`Classic`): `concaveTopEarRadius = 16pt`, `bottomCornerRadius = 22pt`.
  - Non-notch Macs: floating rounded pill (`topCornerRadius = 18pt`, `bottomCornerRadius = 22pt`, `fallbackTopMargin`).
- **Collapsed & Module Preview (`compactBarHeight`)**:
  - Single unified bar height shared by minimized and preview module states (`0pt` vertical shift), adjusted by the 5-step `Notch Height` slider (`-4px` to `0px`, default `0px`).
  - `Capsule` retains its floating pill geometry (`fallbackTopMargin` + `compactBarHeight / 2` corner radius) in both minimized and preview states.
  - `Classic` uses `concaveTopEarRadius = 12pt` when collapsed/peeking and `16pt` when expanded; fixed `horizontalMargin = 16pt` prevents horizontal width bounce during morphs.
- **Selectable Notch Styles** (visual thumbnail cards in *Preferences → General*):
  - **Capsule**: Floating Dynamic Island–style pill separated slightly from the top bezel.
  - **Micro**: Minimalist concave fillet (`6pt` top ears).
  - **Classic** (default): Classic MacBook concave inverted-radius ears.
- **Window Stability, Multi-Display & Lifecycle**: Non-activating `NSPanel` with `.stationary`, `.canJoinAllSpaces`, `.fullScreenAuxiliary`, and `.ignoresCycle`. Supports 3 **Display Modes** (`All Displays`, `Follow Cursor` via zero-wakeup `NSTrackingArea` sensors, and `Primary Display Only`). Slides cleanly upward and hides on macOS **Lock Screen**, **Sleep**, and **Shutdown** (`willPowerOffNotification`). Clicking *Open Hello Notch* from the menu bar opens and holds the notch for **5 seconds** even while the cursor is outside (cancels immediately on hover-in).
- **Zero-Wakeup Hover Sensor & Two-Phase Backing Store**: A lightweight click-through `NotchHoverSensorView` (`NSTrackingArea` with `.activeAlways`) handles collapsed hover detection natively in WindowServer with zero idle global `mouseMoved` wakeups. Once collapsed and settled (`0.45s`), `NotchPanel` shrinks its backing store to a compact idle frame (`maxY` locked to `screenFrame.maxY`, `safeAreaRegions = []`) and restores synchronously before peek/expand/glow.

### 2.2 Split Navigation Bar
On MacBooks with a physical notch, the navigation bar splits symmetrically around the hardware cutout:
- **Left Wing (default 5)**: `Dropzone`, `Clipboard`, `Timers`, `Prayer Times`, `Hydration`
- **Center**: Physical notch clearance
- **Right Wing (default 5 + pinned Settings)**: `Music`, `Teleprompter`, `Mirror`, `Caffeine`, `Battery`, `Settings`

Users can drag and drop modules freely across Left and Right sides in **Preferences → Menu Order** (maximum 5 modules per side, `Settings` pinned on the right). Modules supporting background-only mode (**Music**, **Prayer Times**, **Hydration**, **Battery**, **Clipboard**) show a `"Hidden"` badge when `Show in Notch Bar` is turned off.

### 2.3 Collapsed State (Minimized Indicator)
Auto-sized dynamically using `NSString.size(withAttributes:)` with compact bounds:
- **Left Wing**: Icon(s) only (no text label). Optional Dropzone shelf icon appears if files are staged.
- **Right Wing**: Compact detail value only (`25:00`, `89%`, `17:58`, `Now`, `Done`, or shelf file count).
- **Dimensions**: Minimum wing width `32pt` (physical notch); minimum pill width `68pt` (non-notch).
- **Priority Order**:
  1. Hydration reminder glow (`Drink` / `Now`)
  2. Timers break prompt / countdown done / active Pomodoro, Timer, or Stopwatch
  3. Battery indicator (when charging, `<= 40%`, or when Prayer Times is not due soon)
  4. Prayer Times next prayer (only displayed when remaining time `<= prayerCollapsedLeadMinutes`: `10m`, `30m`, or `60m`)

---

## 3. Visual Tokens & Theming

### 3.1 Theme & Liquid Glass (`NotchLiquidGlassSurface`)
- **Dark** (default): Pure black (`Color.black`) blending seamlessly into the hardware notch.
- **Light**: Clean light surface (`Color(white: 0.96)`) with adaptive `.primary` ink and `NotchColorSystem` contrast tokens.
- **Auto**: Automatically follows macOS System appearance (`Dark` / `Light`) via `AppleInterfaceThemeChangedNotification`.
- **Liquid Glass Toggle & Glass Tint (`20%–100%`)**: Independent translucent macOS glass surface (`NSVisualEffectView` `.hudWindow`, `blendingMode = .behindWindow`, `state = .active`, diagonal specular rim & inner thickness ring) that works consistently across **Dark**, **Light**, and **Auto** in **minimized, preview, and full** notch states. Preferences cards use `LiquidGlassCard` (native `.glassEffect` on macOS 26+ with `NSVisualEffectView` fallback on macOS 15.6+).

### 3.2 Notch Height Slider
- **5-step slider** (`-4px`, `-3px`, `-2px`, `-1px`, `0px`; default `0px`).
- Adjusts the minimized and single-row preview bar height (`compactBarHeight`) while locking header icon positions on expand and keeping width auto-expanding. Adjusting the slider previews **only the single-row module preview bar** for 5 seconds.

### 3.3 Animation Presets (`NotchAnimationStyle`)
Configurable open animation with adjustable duration (`0.10s–0.60s`, 10 steps):
- **Spring Bouncy**: Natural bounce (`dampingFraction: 0.72`)
- **Snappy**: Fast & responsive (`dampingFraction: 0.88`)
- **Smooth Ease-Out**: Smooth, no bounce
- **Elastic Liquid**: Dynamic Island feel (`dampingFraction: 0.60`)
- **Slide Down**: Crisp & linear

### 3.4 Global Glow System, Presets & Contrast Rules (`NotchColorSystem`)
When `showNotchShadowGlow` is enabled, active alerts/reminders emit an open-contour (`NotchOpenOutlineShape`) glow that never leaks across the top bezel. Configured globally in **Preferences → General → Glow Effects**:
- **5 Animation Styles**: `Pulse / Breathe`, `Orbit / Border Sweep`, `Dual Ripple`, `Edge Wave / Shimmer` (default), `Static Glow`
- **Maximum Glow Time**: `1m–30m`
- **11 Curated `GlowColorPreset` Values**: `Red`, `Orange`, `Amber`, `Green`, `Tosca`, `Cyan`, `Blue`, `Purple`, `Pink`, `Light`, `Dark`

**Option A — High-Contrast Lift (`NotchAccentPalette`)**:
All interactive controls, completion views, alert banners, icons, progress arcs, waves, and nav dots derive their colors from `NotchAccentPalette.resolve(tint:darkSurface:)` in `HelloNotch/Core/NotchColorSystem.swift`:
- **Semantic Roles**: `buttonFill`, `buttonForeground` (auto black/white via sRGB luminance threshold `0.65`), `buttonBorder`, `accent` (icons, highlight text, arcs, dots), and `ambient` (radial spotlights & wave gradients).
- **On Dark Surfaces (`Dark Solid` / `Adaptive Glass`)**: Ultra-dark presets (`lum < 0.28`, e.g. `Dark`) are lifted toward silver-gray so buttons, icons, highlight text, arcs, and waves stay clearly legible.
- **On Light Surfaces (`Light`)**: Ultra-light presets (`lum > 0.85`, e.g. `Light`) keep a crisp white button with a subtle dark border while deepening `accent`/`ambient` to slate-gray; bright saturated presets (`lum > 0.62`, e.g. `Amber`, `Cyan`, `Tosca`, `Green`) darken thin `accent` elements so strokes, text, and dots stay sharp on white.

Changing any global glow style, theme, or per-module glow color triggers a **5-second live preview** on the notch.

Configurable per module:
- **Battery**: Separate presets for **Low Battery Glow** and **Full Charge Glow** (automatically overridden to **Red** when `< 5%`).
- **Timers**: Separate presets for **Pomodoro** (default `Blue`), **Timer** (default `Blue`), and **Stopwatch**.
- **Prayer Times**: Single glow preset synced to progress bar, bell curve arc, upcoming node, collapsed icon, and nav dot.
- **Hydration**: Single glow preset synced to the 3-layer wave palette, Daily Goal bar, `+1` button, reminder banner, collapsed icon, and nav dot.

### 3.5 Typography & Card Style
- **Numeric Displays**: System rounded font with `.monospacedDigit()` to prevent horizontal jitter during countdowns/updates.
- **Bento Cards**: `RoundedRectangle(cornerRadius: 14, style: .continuous)` filled with `Color.white.opacity(0.055)` and hairline stroke `Color.white.opacity(0.09)` (`0.75pt`).
- **Unified Alert Banner (`NotchAlertBanner`)**: Shared borderless banner component with soft tinted glow, SF Symbol icon, title, concise 1-line subtitle, optional primary action button, and dismiss button (used across Timers, Hydration, and Battery).

---

## 4. Module UI Specifications

| Module | Layout & Key Visual Elements |
| :--- | :--- |
| **Dropzone** | Combined Shelf file staging & AirDrop drop zone. Reliable hover `NSTrackingArea` reveals the `×` remove button on staged tiles. No pulsing dot on minimized notch. |
| **Clipboard** | Local history with List/Grid toggle, category filters (`All`, `Text`, `Link`, `Image`, `Doc`), one-click copy, and retention limit pruning. |
| **Timers** | Native segmented picker (`Pomodoro` \| `Timer` \| `Stopwatch`) with symmetrical 4-row layout: top presets/reset (plus compact borderless-icon `Work` & `Eye Rest` header badges during Work Mode, hidden off-hours), centered display (`.00` ms hidden until started on Timer/Stopwatch), state description, bottom action buttons (`Start` + `Pomodoro`/`Break`). Includes Eye Rest active banner (`Look 20 ft away`, countdown, `Done` / `Skip`). Custom inputs use matching `[ MMM ] : [ SS ]` boxes (`width: 78pt`, max 3-digit minutes). |
| **Prayer Times** | Full-width header + smooth `sin²` bell curve with 5 column-aligned prayer dots, pulsing current-time marker (advancing past Isha toward Fajr), and inline prev→next progress bar. Colors follow `prayerGlowColor`. |
| **Hydration** | **Deep Ocean Parallax** 3-layer wave canvas (`10s`/`15s`/`20s`, synchronous `Canvas` at 30fps) with **13 rising underwater bubbles** clipped strictly inside the front wave body, spring-animated water level, segmented glowing capsule progress bar, adaptive hero ink, and hover/press button styles synced to `hydrationGlowColor`. |
| **Music** | 3-line bento layout: Line 1 source app pill (left) & Lyrics / Reload / Fullscreen buttons (right); Line 2 rotating vinyl disc (`82pt`, holds angle & full size on pause), track title, artist, and live seek bar; Line 3 centered transport controls tinted via `musicGlowColor`. Mini Notch shows rounded `18×18pt` artwork + equalizer bars. **Fullscreen Sing Mode** uses a `40%` control / `60%` read-only auto-following lyrics split with a `With Lyrics / Without Lyrics` spring toggle and clean capsule dropdowns for **Font Size**, **Sync**, and **Speed**. |
| **Teleprompter** | Multi-script manager persisted locally (`teleprompter_scripts.json`), pin/unpin, subtle eye-line highlight, Play/Pause (`Space`), reading lock (prevents accidental collapse while reading), manual nudge (`↑`/`↓`), WPM & font size controls, and centered floating always-on-top Pop Out window. |
| **Mirror** | On-demand camera preview (never auto-starts on tab switch), horizontal flip, one-click photo capture with Scale Bounce + Flash animation, and centered floating always-on-top Pop Out window. |
| **Caffeine** | Native `IOKit.pwr_mgt` Keep Awake utility aligned to Timers row 2 (empty row 1 spacer), quick presets (`15m`, `30m`, `1h`, `2h`, custom), default `30m`, and optional auto-disable on low battery. |
| **Battery** | Bento layout focused purely on the Mac's battery: Left card with 24-segment radial `BatterySegmentedRingView` + centered percentage + `timeRemainingText` scaled to target thresholds; Right top full-width `POWER DRAW` smooth bezier **Line Gradient Chart** (`Peak` / `Avg` footer); Right bottom `CYCLES` & `POWER` cards. Colors follow `< 5% → Red`, `<= Low Threshold → Low Glow`, `> Low Threshold → Full Glow`. |

---

## 5. Preferences System

- Standard normal-level window (`window.level = .normal`) always centered on `screen.visibleFrame` — never forced always-on-top. Reopening Settings from the notch brings the existing Preferences window cleanly to the front at `.normal` level (`NSApp.activate()`, `orderFrontRegardless()`, `makeKey()`), and other apps stack naturally over it when focused.
- Sidebar uses the macOS **Accent Line Indicator** (`#0A84FF` bar) with monochrome outline SF Symbols grouped under `CORE` (`General`, `Menu Order`), `MODULES` (all **10 modules** matching default notch order, with **Music** right after **Hydration**), and `SYSTEM` (`Permissions`, `About`).
- **General** organized into 6 clear sections: `Startup`, `Appearance`, `Glow Effects`, `Display` (`All Displays` / `Follow Cursor` / `Primary Display Only`), `Interaction`, and `Animation`.
- Module Preferences follow a consistent hierarchy: `Module` → core controls → `Alerts & Display` → `Glow Effects`, with subtle `spring(response: 0.28, dampingFraction: 0.90)` disclosure animations when toggling features (including `Work Mode`, `Lunch Break`, and `Eye Rest` in **Timers**, where disabling `Work Mode` also hides `Lunch Break`).
- **Launch at Login** uses the unified `PermissionCardView(kind: .loginItems)` card (moves to a compact row once granted).
- **About & License View**: Horizontal header with version/build, inline update status (`Checking...` / `You're up to date` / `Update available` / error), & blue Sparkle **Check for Updates** button (activates app & lowers notch panel cleanly), offline privacy badge, grouped links (`Report a Bug`, `Request a Feature`, `Source Code on GitHub`), social bar (`Get more useful apps at @bybangdamar` → custom white SVG icons for TikTok, Instagram, YouTube), **License** row opening a modal sheet (with `×` close button) listing Sparkle 2 (MIT), Indonesia Cities Dataset, and Apple System Frameworks, and bottom-right `Quit App` button.
- Native macOS `.alert` dialogs (with `.destructive` and `.cancel` roles) for all destructive confirmations (`Quit Hello Notch`, `Clear Clipboard History`, `Reduce Clipboard History Limit`, `Clear Teleprompter Script`).

---

## 6. DMG Installer Design

The release disk image (`scripts/build_dmg.sh`) uses a clean light-theme macOS installer window built with Finder `.DS_Store` persistence:

- **Window Geometry & Chrome**: `600×380` content area (`{240, 180, 840, 588}` bounds) with toolbar, status bar, sidebar, and path bar hidden (`ShowToolbar`, `ShowStatusBar`, `ShowSidebar`, `pathbar visible = false`).
- **HiDPI Background (`.background/background.tiff`)**: Combined `1x` (`600×380`) and `2x` (`1200×760`) soft light gradient (`#F9FBFF → #EAEFF9`) with subtle centered glow, generated via Swift/AppKit and merged with `tiffutil -cathidpicheck` so `scrollPosition` stays `(0, 0)`.
- **Header & Copy (100% English, Centered)**:
  - Title: **`Install Hello Notch`**
  - Subtitle: **`Drag Hello Notch onto Applications, or double-click to install`**
- **Icons & Flow**: `Applications` alias at `{170, 210}` (left), bold blue arrow pointing left centered between icons, `Hello Notch.app` at `{430, 210}` (right) (`icon size = 124pt`, `text size = 13pt`, `shows item info = false`, `arrangeBy = none`).
- **Custom Volume Icon**: Generated from `AppIcon.appiconset` via `iconutil` as `.VolumeIcon.icns`, applied after Finder closes the window with `xcrun SetFile -c icnC`, `-a V` (hidden helper files), and `-a C` (custom volume icon flag).
- **Automated `.DS_Store` Verification**: Every build mounts writable without `-nobrowse`, commits layout via a retry loop on `make new Finder window`, and validates the binary `.DS_Store` records (`icvp`, `bwsp`, `Iloc`) before compressing to `ULFO` DMG.

---

## 7. Architecture Overview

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
│   ├── Clipboard/    # Local NSPasteboard history & migration
│   ├── Hydration/    # Daily goal tracking & interval reminders
│   ├── Mirror/       # On-demand AVCaptureSession preview & Pop Out
│   ├── Music/        # mediaremote-adapter engine, vinyl disc UI, LRCLIB lyrics & Sing Mode
│   ├── PrayerTimes/  # Offline astronomical calculator + indonesia_cities.json
│   ├── Shelf/        # Drag-and-drop file staging with NSTrackingArea hover
│   ├── Teleprompter/ # Auto/manual scroll script reader & Pop Out
│   └── Timers/       # Pomodoro, Countdown Timer, Stopwatch
└── Preferences/      # General, Menu Order (cross-side drag & drop), Module settings, License, About
```
