# Hello Notch — Design Specification

## 1. Design Philosophy

Hello Notch transforms the MacBook camera notch into a native, calm, and high-utility workspace hub. The visual language follows three core principles:

- **Native Harmony**: Seamless integration with the physical notch bezel using concave top ears, dark-first surfaces, and native macOS `.alert` confirmations and segmented pickers.
- **Glanceable & Minimal**: Collapsed state shows only essential micro-status (icon left, value right); expanded state presents clean bento-style cards with strong typographic hierarchy and zero clutter.
- **Intentional Motion & Low Overhead**: All animations respond smoothly to user interaction, while timers, camera preview, and battery monitoring avoid heavy idle polling.

---

## 2. Shell Geometry & Layout

### 2.1 Notch Shape (`NotchShape`) & Themes (`NotchShapeTheme`)
- **Expanded**:
  - Physical notch Macs (`Cupertino Classic`): `concaveTopEarRadius = 16pt`, `bottomCornerRadius = 22pt`.
  - Non-notch Macs: floating rounded pill (`topCornerRadius = 16pt`, `bottomCornerRadius = 22pt`, `fallbackTopMargin`).
- **Collapsed**:
  - Physical notch Macs (`Cupertino Classic`): `concaveTopEarRadius = 8pt`, `bottomCornerRadius = 14pt`, height matches the real physical notch (`state.metrics.collapsedSize.height` + 5-step height offset).
  - Non-notch Macs: capsule pill (`height + 2pt`).
- **Selectable Notch Themes**:
  - **Obsidian Capsule**: Floating Dynamic Island–style pill separated slightly from the top bezel.
  - **Stealth Micro**: Minimalist concave fillet (`6pt` top ears).
  - **Cupertino Classic** (default): Classic MacBook concave inverted-radius ears (`16pt` expanded / `8pt` collapsed).
- **Window Stability**: Non-activating `NSPanel` with `.stationary`, `.canJoinAllSpaces`, `.fullScreenAuxiliary`, and `.ignoresCycle` so clicking the desktop does not shift the notch. Slides cleanly upward on macOS Lock Screen.
- **Zero-Wakeup Hover Sensor & Two-Phase Backing Store**: A lightweight click-through `NotchHoverSensorView` (`NSTrackingArea` with `.activeAlways`) handles collapsed hover detection natively in WindowServer with zero idle global `mouseMoved` wakeups. Once collapsed and settled (`0.45s`), `NotchPanel` shrinks its backing store to a compact idle frame and restores synchronously before peek/expand/glow.

### 2.2 Split Navigation Bar
On MacBooks with a physical notch, the navigation bar splits symmetrically around the hardware cutout:
- **Left Wing (default 5)**: `Dropzone`, `Clipboard`, `Timers`, `Prayer Times`, `Hydration`
- **Center**: Physical notch clearance
- **Right Wing (default 4 + pinned Settings)**: `Teleprompter`, `Mirror`, `Caffeine`, `Battery`, `Settings`

Users can drag and drop modules freely across Left and Right sides in **Preferences → Menu Order** (maximum 5 modules per side, `Settings` pinned on the right). Modules supporting background-only mode (**Prayer Times**, **Hydration**, **Battery**, **Clipboard**) show a `"Hidden"` badge when `Show in Notch Bar` is turned off.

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

### 3.1 Skin Modes
- **Dark Solid** (default): Pure black (`Color.black`) blending seamlessly into the hardware notch.
- **Adaptive Glass**: `VisualEffectBackground` (`.hudWindow`, `.behindWindow`) layered with `Color.black.opacity(0.38)`.
- **Light**: Clean light surface with adaptive `.primary` ink and `contrastForeground(on:)` buttons. Collapsed/minimized notch is always forced black to blend with the bezel.

### 3.2 Notch Height Slider
- Replaces the legacy `Compact` / `Spacious` presets with a **5-step slider** (`-4px` to `+4px`).
- Adjusts both minimized and preview menu heights while keeping width auto-expanding.

### 3.3 Animation Presets (`NotchAnimationStyle`)
Configurable open animation with adjustable duration (`0.10s–0.60s`, 10 steps):
- **Spring Bouncy**: Natural bounce (`dampingFraction: 0.72`)
- **Snappy**: Fast & responsive (`dampingFraction: 0.88`)
- **Smooth Ease-Out**: Smooth, no bounce
- **Elastic Liquid**: Dynamic Island feel (`dampingFraction: 0.60`)
- **Slide Down**: Crisp & linear

### 3.4 Global Glow System & Presets
When `showNotchShadowGlow` is enabled, active alerts/reminders emit an open-contour (`NotchOpenOutlineShape`) glow that never leaks across the top bezel. Configured globally in **Preferences → General → Glow Effects**:
- **5 Animation Styles**: `Pulse / Breathe`, `Orbit / Border Sweep`, `Dual Ripple`, `Edge Wave / Shimmer` (default), `Static Glow`
- **Maximum Glow Time**: `1m–30m`
- **11 Curated `GlowColorPreset` Values**: `Red`, `Orange`, `Amber`, `Green`, `Tosca`, `Cyan`, `Blue`, `Purple`, `Pink`, `Light`, `Dark`

Changing any global glow style, theme, or per-module glow color triggers a **5-second live preview** on the notch.

Configurable per module:
- **Battery**: Separate presets for **Low Battery Glow** and **Full Charge Glow** (automatically overridden to **Red** when `< 5%`).
- **Timers**: Separate presets for **Focus** (default `Blue`), **Timer** (default `Blue`), and **Stopwatch**.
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
| **Timers** | Native segmented picker (`Focus` \| `Timer` \| `Stopwatch`) with symmetrical 4-row layout: top presets/reset (plus compact borderless-icon `Work` & `Eye Rest` header badges during Work Mode, hidden off-hours), centered display (`.00` ms hidden until started on Timer/Stopwatch), state description, bottom action buttons (`Start` + `Focus`/`Break`). Includes Eye Rest active banner (`Look 20 ft away`, countdown, `Done` / `Skip`). Custom inputs use matching `[ MMM ] : [ SS ]` boxes (`width: 78pt`, max 3-digit minutes). |
| **Prayer Times** | Full-width header + smooth `sin²` bell curve with 5 column-aligned prayer dots, pulsing current-time marker (advancing past Isha toward Fajr), and inline prev→next progress bar. Colors follow `prayerGlowColor`. |
| **Hydration** | **Deep Ocean Parallax** 3-layer slow wave canvas (`18s`/`24s`/`30s`, 30fps `.drawingGroup()`), spring-animated water level, segmented glowing capsule progress bar, adaptive hero ink, and hover/press button styles synced to `hydrationGlowColor`. |
| **Teleprompter** | Multi-script manager persisted locally (`teleprompter_scripts.json`), pin/unpin, subtle eye-line highlight, Play/Pause (`Space`), reading lock (prevents accidental collapse while reading), manual nudge (`↑`/`↓`), WPM & font size controls, and centered floating always-on-top Pop Out window. |
| **Mirror** | On-demand camera preview (never auto-starts on tab switch), horizontal flip, one-click photo capture with Scale Bounce + Flash animation, and centered floating always-on-top Pop Out window. |
| **Caffeine** | Native `IOKit.pwr_mgt` Keep Awake utility aligned to Timers row 2 (empty row 1 spacer), quick presets (`15m`, `30m`, `1h`, `2h`, custom), default `30m`, and optional auto-disable on low battery. |
| **Battery** | Bento layout focused purely on the Mac's battery: Left card with 24-segment radial `BatterySegmentedRingView` + centered percentage + `timeRemainingText` scaled to target thresholds; Right top full-width `POWER DRAW` smooth bezier **Line Gradient Chart** (`Peak` / `Avg` footer); Right bottom `CYCLES` & `POWER` cards. Colors follow `< 5% → Red`, `<= Low Threshold → Low Glow`, `> Low Threshold → Full Glow`. |

---

## 5. Preferences System

- Standard normal-level window (`window.level = .normal`) always centered on `screen.visibleFrame` — never forced always-on-top.
- Sidebar order: `General`, `Menu Order`, `Permissions`, all **9 modules** matching default notch order, and `About` pinned at the bottom.
- **General** organized into 5 clear sections: `Startup`, `Appearance`, `Glow Effects`, `Interaction`, and `Animation`.
- Module Preferences follow a consistent hierarchy: `Module` → core controls → `Alerts & Display` → `Glow Effects`, with subtle `spring(response: 0.28, dampingFraction: 0.90)` disclosure animations when toggling features (including `Work Mode`, `Lunch Break`, and `Eye Rest` in **Timers**, where disabling `Work Mode` also hides `Lunch Break`).
- **Launch at Login** uses the unified `PermissionCardView(kind: .loginItems)` card (moves to a compact row once granted).
- Native macOS `.alert` dialogs (with `.destructive` and `.cancel` roles) for all destructive confirmations (`Quit Hello Notch`, `Clear Clipboard History`, `Reduce Clipboard History Limit`, `Clear Teleprompter Script`).
- **About View**: App icon, version/build, Sparkle **Check for Updates...**, privacy summary, `Report Bug` / `GitHub` links, social links (`Got an idea for Hello Notch? Say hi to @bybangdamar` → TikTok, Instagram, YouTube), and `Quit Hello Notch` button.

---

## 6. Architecture Overview

```text
Hello Notch/
├── App/              # @main entry point, AppDelegate, status item, window lifecycle
├── Core/             # NotchShellView, NotchShapesAndGlow, NotchWindowController, AppSettings,
│                     # NotchState, NotchGeometry, NotchAlertBanner, UpdaterController (Sparkle 2)
├── Models/           # NotchModule, AppPreferencesTypes, ShelfItem
├── Modules/
│   ├── AirDrop/      # Quick AirDrop sharing service & UI
│   ├── Battery/      # Event-driven IOKit.ps monitor & bento UI
│   ├── Clipboard/    # Local NSPasteboard history & migration
│   ├── Hydration/    # Daily goal tracking & interval reminders
│   ├── Mirror/       # On-demand AVCaptureSession preview & Pop Out
│   ├── PrayerTimes/  # Offline astronomical calculator + indonesia_cities.json
│   ├── Shelf/        # Drag-and-drop file staging with NSTrackingArea hover
│   ├── Teleprompter/ # Auto/manual scroll script reader & Pop Out
│   └── Timers/       # Pomodoro, Countdown Timer, Stopwatch
└── Preferences/      # General, Menu Order (cross-side drag & drop), Module settings, About
```
