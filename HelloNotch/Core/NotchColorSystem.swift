import AppKit
import SwiftUI

/// Relative luminance (0.0 = black, 1.0 = white) calculated in sRGB.
func colorLuminance(_ color: Color) -> CGFloat {
    guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return 0.5 }
    return 0.299 * rgb.redComponent + 0.587 * rgb.greenComponent + 0.114 * rgb.blueComponent
}

/// Returns a high-contrast foreground color (black or white) for a filled background.
func contrastForeground(on background: Color) -> Color {
    colorLuminance(background) > 0.65 ? .black : .white
}

/// Returns a readable accent color on dark or light notch surfaces using Option A (High-Contrast Lift).
func readableAccent(for color: Color, darkSurface: Bool = true) -> Color {
    NotchAccentPalette.resolve(tint: color, darkSurface: darkSurface).accent
}

/// Semantic color tokens derived from any `GlowColorPreset` (or arbitrary `Color`)
/// and the active notch surface (`dark` vs `light`).
///
/// Implements **Option A (High-Contrast Lift)**:
/// - On **Dark** surfaces: ultra-dark presets (`lum < 0.28`, e.g. `Dark`) are lifted to silver-gray
///   so buttons, icons, highlight text, progress arcs, and waves remain clearly visible.
/// - On **Light** surfaces: ultra-light presets (`lum > 0.85`, e.g. `Light`) keep a crisp white button
///   with a subtle dark border while lifting `accent`/`ambient` to slate-gray; bright saturated
///   presets (`lum > 0.62`, e.g. `Amber`, `Cyan`, `Tosca`, `Green`) darken `accent` slightly so
///   thin strokes, dots, and text stay sharp against white.
struct NotchAccentPalette {
    let buttonFill: Color
    let buttonForeground: Color
    let buttonBorder: Color
    let accent: Color
    let ambient: Color

    static func resolve(tint: Color, darkSurface: Bool) -> NotchAccentPalette {
        guard let rgb = NSColor(tint).usingColorSpace(.sRGB) else {
            return NotchAccentPalette(
                buttonFill: tint,
                buttonForeground: contrastForeground(on: tint),
                buttonBorder: .clear,
                accent: tint,
                ambient: tint
            )
        }

        let lum = 0.299 * rgb.redComponent + 0.587 * rgb.greenComponent + 0.114 * rgb.blueComponent

        if darkSurface {
            // Option A on Dark surface: lift ultra-dark presets (e.g. Dark #242424) toward silver-gray.
            if lum < 0.28 {
                let lifted = rgb.blended(withFraction: 0.52, of: .white) ?? NSColor(white: 0.56, alpha: 1.0)
                let waveLifted = rgb.blended(withFraction: 0.36, of: .white) ?? NSColor(white: 0.44, alpha: 1.0)
                let fill = Color(nsColor: lifted)
                return NotchAccentPalette(
                    buttonFill: fill,
                    buttonForeground: contrastForeground(on: fill),
                    buttonBorder: .clear,
                    accent: fill,
                    ambient: Color(nsColor: waveLifted)
                )
            }
            return NotchAccentPalette(
                buttonFill: tint,
                buttonForeground: contrastForeground(on: tint),
                buttonBorder: .clear,
                accent: tint,
                ambient: tint
            )
        } else {
            // Option A on Light surface:
            // 1. Ultra-light presets (e.g. Light #FFFFFF): crisp bordered white button + slate accent.
            if lum > 0.85 {
                let slateAccent = Color(red: 0.33, green: 0.35, blue: 0.38)
                let slateAmbient = Color(red: 0.56, green: 0.58, blue: 0.61)
                return NotchAccentPalette(
                    buttonFill: .white,
                    buttonForeground: .black,
                    buttonBorder: Color.black.opacity(0.22),
                    accent: slateAccent,
                    ambient: slateAmbient
                )
            }
            // 2. Bright presets (Amber, Cyan, Tosca, Green): darken thin foreground accents slightly.
            if lum > 0.62 {
                let darkened = rgb.blended(withFraction: 0.36, of: .black) ?? rgb
                let ambientDarkened = rgb.blended(withFraction: 0.18, of: .black) ?? rgb
                return NotchAccentPalette(
                    buttonFill: tint,
                    buttonForeground: contrastForeground(on: tint),
                    buttonBorder: Color.black.opacity(0.08),
                    accent: Color(nsColor: darkened),
                    ambient: Color(nsColor: ambientDarkened)
                )
            }
            return NotchAccentPalette(
                buttonFill: tint,
                buttonForeground: contrastForeground(on: tint),
                buttonBorder: .clear,
                accent: tint,
                ambient: tint
            )
        }
    }
}

extension GlowColorPreset {
    func palette(darkSurface: Bool) -> NotchAccentPalette {
        NotchAccentPalette.resolve(tint: color, darkSurface: darkSurface)
    }

    func palette(for colorScheme: ColorScheme) -> NotchAccentPalette {
        palette(darkSurface: colorScheme == .dark)
    }
}
