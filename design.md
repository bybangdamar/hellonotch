# Hello Notch — Design Specification

## 1. Design Philosophy

Hello Notch transforms the MacBook camera notch into a native, calm, and high-utility workspace hub. The visual language follows three core principles:

- **Native Harmony**: Seamless integration with the physical notch bezel using concave top ears, dark-first surfaces, and native macOS `.alert` confirmations and segmented pickers.
- **Glanceable & Minimal**: Collapsed state shows only essential micro-status (icon left, value right); expanded state presents clean bento-style cards with strong typographic hierarchy and zero clutter.
- **Intentional Motion & Low Overhead**: All animations respond smoothly to user interaction, while timers, camera preview, and battery monitoring avoid heavy idle polling.

---

## 2. Shell Geometry & Layout

### 2.1 Notch Shape (`NotchShape`)
- **Expanded**:
  - Physical notch Macs: `concaveTopEarRadius = 12pt`, `bottomCornerRadius = 22pt`.
  - Non-notch Macs: floating rounded pill (`topCornerRadius = 16pt`, `bottomCornerRadius = 22pt`, `fallbackTopMargin`).
- **Collapsed**:
  - Physical notch Macs: `concaveTopEarRadius = 6pt`, `bottomCornerRadius = 14pt`, height matches the real physical notch (`state.metrics.collapsedSize.height`).
  - Non-notch Macs: capsule pill (`height + 2pt`).
- **Window Stability**: Non-activating `NSPanel` with `.stationary`, `.canJoinAllSpaces`, `.fullScreenAuxiliary`, and `.ignoresCycle` so clicking the desktop does not shift the notch.

### 2.2 Split Navigation Bar
On MacBooks with a physical notch, the navigation bar splits symmetrically around the hardware cutout:
- **Left Wing (default 5)**: `Dropzone`, `Clipboard`, `Timers`, `Prayer Times`, `Hydration`
- **Center**: Physical notch clearance
- **Right Wing (default 3 + pinned Settings)**: `Teleprompter`, `Mirror`, `Battery`, `Settings`

Users can drag and drop modules freely across Left and Right sides in **Preferences → Menu Order** (maximum 5 modules per side, `Settings` pinned on the right).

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
- **Dark Solid**: Pure black (`Color.black`) blending seamlessly into the hardware notch.
- **Adaptive Glass**: `VisualEffectBackground` (`.hudWindow`, `.behindWindow`) layered with `Color.black.opacity(0.38)`.

### 3.2 Notch Size Presets
- **Compact**: `560 × 226 pt` (+ physical notch safe top height when expanded)
- **Spacious**: `660 × 280 pt` (+ physical notch safe top height when expanded)

### 3.3 Animation Presets (`NotchAnimationStyle`)
Configurable open animation with adjustable duration (`0.10s–0.60s`, 10 steps):
- **Spring Bouncy**: Natural bounce (`dampingFraction: 0.72`)
- **Snappy**: Fast & responsive (`dampingFraction: 0.88`)
- **Smooth Ease-Out**: Smooth, no bounce
- **Elastic Liquid**: Dynamic Island feel (`dampingFraction: 0.60`)
- **Slide Down**: Crisp & linear

### 3.4 Animated Breathing Glow & Presets
When `showNotchShadowGlow` is enabled, active alerts/reminders emit a borderless animated breathing glow (`1.4s` ease-in-out autoreverse, opacity `0.35 → 0.78`, shadow radius `8 → 18pt`). Users select from 8 curated `GlowColorPreset` values (no arbitrary color picker):
- `Red`, `Orange`, `Amber`, `Green`, `Cyan`, `Blue`, `Purple`, `Pink`

Configurable per module:
- **Battery**: Separate presets for **Low Battery Glow** and **Full Charge Glow** (automatically overridden to **Red** when `< 5%`).
- **Timers**: Separate presets for **Pomodoro**, **Timer**, and **Stopwatch**.
- **Prayer Times**: Single glow preset synced to progress bar, elapsed arc, upcoming node, collapsed icon, and nav dot.
- **Hydration**: Single glow preset synced to Daily Goal bar, `+1` button, reminder banner, collapsed icon, and nav dot.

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
| **Timers** | Native segmented picker (`Pomodoro` \| `Timer` \| `Stopwatch`) with symmetrical 4-row layout: top presets/reset, centered display (`.00` ms hidden until started on Timer/Stopwatch), state description, bottom action buttons. Custom inputs use matching `[ MMM ] : [ SS ]` boxes (`width: 78pt`, max 3-digit minutes). |
| **Prayer Times** | Two-column layout: Left shows next prayer name, scheduled time, live `HH:mm:ss left` countdown, horizontal progress bar, and city/method; Right shows time-proportional curved solar arc (`Fajr → Isha`) with glowing sun/moon marker and 5-column daily schedule row. Colors follow `prayerGlowColor`. |
| **Hydration** | Centered hero state (`NEXT REMINDER` and `Every Xm` pill in neutral white; `TIME TO DRINK` tinted with glow color; `DAILY GOAL REACHED` in green). Bottom Daily Goal bar and `+1` button tinted with `hydrationGlowColor`, plus `-` and reset controls. |
| **Teleprompter** | Local script editor, subtle horizontal eye-line highlight near top center, Play/Pause (`Space`), manual nudge (`↑`/`↓`), scroll speed slider, font size (`A-`/`A+`), and floating always-on-top Pop Out window. |
| **Mirror** | On-demand camera preview (never auto-starts on tab switch), horizontal flip toggle, and floating always-on-top Pop Out window. |
| **Battery** | Bento layout: Left card with 24-segment radial `BatterySegmentedRingView` + centered percentage + `timeRemainingText` scaled to user's configured target thresholds; Right top full-width `POWER DRAW` smooth bezier **Line Gradient Chart** (dashed gridlines, vertical gradient fill, glowing endpoint dot, `Peak` / `Avg` footer); Right bottom `CYCLES` & `POWER` cards. Colors follow `< 5% → Red`, `<= Low Threshold → Low Glow`, `> Low Threshold → Full Glow`. |

---

## 5. Preferences System

- Standard normal-level window (`window.level = .normal`) — never forced always-on-top.
- Sidebar order: `General`, `Menu Order`, then all 8 modules matching default notch order, and `About` pinned at the bottom.
- Consistent native segmented pickers (`PreferencesSegmentedControl`) and aligned sliders (`Duration / Response` & `Hover Delay` share 10 steps; Teleprompter sliders share identical width and trailing value alignment).
- Unified `Section("Notifications & Display")` always positioned at the **bottom** of modules that support alerts (`Timers`, `Prayer Times`, `Hydration`, `Battery`) with split `Notification Alert`, `Notification Sound`, `Show Glow on Reminder` (+ glow color preset dropdown), and `Show on Collapse`.
- Native macOS `.alert` dialogs (with `.destructive` and `.cancel` roles) for all destructive confirmations (`Quit Hello Notch`, `Clear Clipboard History`, `Reduce Clipboard History Limit`, `Clear Teleprompter Script`).
- **About View**: App icon, version/build, Sparkle **Check for Updates...**, privacy summary, `Report Bug` / `GitHub` links, social links (`Got an idea for Hello Notch? Say hi to @bybangdamar` → TikTok, Instagram, YouTube), and `Quit Hello Notch` button.

---

## 6. Architecture Overview

```text
Hello Notch/
├── App/              # @main entry point, AppDelegate, status item, window lifecycle
├── Core/             # NotchShellView, NotchWindowController, AppSettings, NotchState,
│                     # NotchGeometry, NotchAlertBanner, UpdaterController (Sparkle 2)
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
