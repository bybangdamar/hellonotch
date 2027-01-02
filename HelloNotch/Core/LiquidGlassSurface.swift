import AppKit
import SwiftUI

/// Optical parameters mapped smoothly from the user's existing `20%–100%` Liquid Glass intensity slider
/// (`liquidGlassTintLevel` `1...5` → normalized `t ∈ [0.2, 1.0]`) and active appearance (`isDark`).
struct LiquidGlassOpticalTokens {
    /// Normalized intensity in `0.2...1.0`.
    let t: Double
    let isDark: Bool

    init(intensity: Double, isDark: Bool) {
        self.t = min(1.0, max(0.2, intensity))
        self.isDark = isDark
    }

    private static func lerp(_ minVal: Double, _ maxVal: Double, _ t: Double) -> Double {
        let u = (t - 0.2) / 0.8
        return minVal + (maxVal - minVal) * max(0.0, min(1.0, u))
    }

    var material: NSVisualEffectView.Material {
        // Use a single consistent compositor material across 20%–100% so dragging Glass Tint
        // scales smoothly without an abrupt material swap mid-slider.
        .hudWindow
    }

    var appearanceName: NSAppearance.Name {
        isDark ? .darkAqua : .aqua
    }

    /// Backdrop blur presence scaled smoothly from airy clear glass (`20%`) to full frosted blur (`100%`).
    var backdropOpacity: Double {
        Self.lerp(0.76, 1.0, t)
    }

    /// Adaptive glass tint fill opacity scaled smoothly across `20%–100%`.
    var tintFillColor: Color {
        if isDark {
            return Color.white.opacity(Self.lerp(0.03, 0.09, t))
        } else {
            return Color.white.opacity(Self.lerp(0.10, 0.56, t))
        }
    }

    /// Subtle dark backing wash for Dark Mode so 20%–100% scales from clear smoke to deep obsidian glass.
    var depthWashColor: Color {
        isDark ? Color.black.opacity(Self.lerp(0.10, 0.52, t)) : Color.clear
    }

    /// Inner dark lensing thickness ring directly beneath the specular rim.
    var innerThicknessColor: Color {
        Color.black.opacity(isDark ? 0.18 : 0.08)
    }

    /// Diagonal specular rim catch-light gradient scaled softly by `t`.
    var specularRimGradient: LinearGradient {
        let scale = Self.lerp(0.74, 1.0, t)
        if isDark {
            return LinearGradient(
                stops: [
                    .init(color: Color.white.opacity(0.30 * scale), location: 0.0),
                    .init(color: Color.white.opacity(0.04 * scale), location: 0.48),
                    .init(color: Color.white.opacity(0.16 * scale), location: 1.0)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        } else {
            return LinearGradient(
                stops: [
                    .init(color: Color.white.opacity(0.55 * scale), location: 0.0),
                    .init(color: Color.white.opacity(0.08 * scale), location: 0.48),
                    .init(color: Color.white.opacity(0.28 * scale), location: 1.0)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    var shadowColor: Color {
        let base = isDark ? 0.28 : 0.12
        return Color.black.opacity(base * Self.lerp(0.55, 1.0, t))
    }

    var shadowRadius: CGFloat { 12 }
    var shadowY: CGFloat { 4 }
}

/// Reusable authentic Liquid Glass background surface supporting:
/// - **macOS 26 (Tahoe)+**: native SwiftUI `.glassEffect(.regular, in: shape)`
/// - **macOS 15.6–15.x**: high-fidelity 5-layer `NSVisualEffectView` + specular rim fallback
struct LiquidGlassSurface<S: InsettableShape>: View {
    let shape: S
    let isDark: Bool
    let intensity: Double
    var includeOuterShadow: Bool = false

    var body: some View {
        let tokens = LiquidGlassOpticalTokens(intensity: intensity, isDark: isDark)

        ZStack {
            if #available(macOS 26.0, *) {
                Color.clear
                    .glassEffect(
                        .regular.tint(tokens.tintFillColor),
                        in: shape
                    )
                    .environment(\.colorScheme, isDark ? .dark : .light)
                shape
                    .fill(tokens.depthWashColor)
                    .allowsHitTesting(false)
            } else {
                VisualEffectBackground(
                    material: tokens.material,
                    blendingMode: .behindWindow,
                    state: .active,
                    appearanceName: tokens.appearanceName
                )
                .opacity(tokens.backdropOpacity)
                .clipShape(shape)

                shape
                    .fill(tokens.depthWashColor)
                    .allowsHitTesting(false)

                shape
                    .fill(tokens.tintFillColor)
                    .allowsHitTesting(false)
            }

            // Layer 3: Inner glass thickness ring (0.75pt)
            shape
                .inset(by: 0.75)
                .strokeBorder(tokens.innerThicknessColor, lineWidth: 0.75)
                .allowsHitTesting(false)

            // Layer 4: Diagonal specular rim catch-light (0.75pt–1pt)
            shape
                .strokeBorder(tokens.specularRimGradient, lineWidth: 0.9)
                .allowsHitTesting(false)
        }
        .shadow(
            color: includeOuterShadow ? tokens.shadowColor : .clear,
            radius: includeOuterShadow ? tokens.shadowRadius : 0,
            x: 0,
            y: includeOuterShadow ? tokens.shadowY : 0
        )
    }
}

/// Native macOS 26+ `NSGlassEffectView` bridge delivering WindowServer-rendered optical refraction
/// (Control Center Liquid Glass look) with zero Screen Recording or Camera permissions.
@available(macOS 26.0, *)
private struct NativeGlassEffectBackground: NSViewRepresentable {
    let isDark: Bool
    let intensity: Double
    let cornerRadius: CGFloat

    func makeNSView(context: Context) -> NSGlassEffectView {
        let view = NSGlassEffectView()
        view.contentView = nil
        applyConfiguration(to: view)
        return view
    }

    func updateNSView(_ nsView: NSGlassEffectView, context: Context) {
        applyConfiguration(to: nsView)
    }

    private func applyConfiguration(to view: NSGlassEffectView) {
        var didChange = false
        let targetAppearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        if view.appearance?.name != targetAppearance?.name {
            view.appearance = targetAppearance
            didChange = true
        }

        // Keep .clear and nil tintColor so WindowServer ALWAYS renders pure real optical refraction
        // across all 20%–100% Glass Tint steps (tinting is applied as a clean SwiftUI wash overlay).
        if view.style != .clear {
            view.style = .clear
            didChange = true
        }

        let clampedRadius = max(0, cornerRadius)
        if abs(view.cornerRadius - clampedRadius) > 0.25 {
            view.cornerRadius = clampedRadius
            didChange = true
        }

        if view.tintColor != nil {
            view.tintColor = nil
            didChange = true
        }

        if didChange {
            view.needsLayout = true
            view.needsDisplay = true
        }
    }
}

/// Deterministic behind-window glass surface specifically engineered for the floating `NotchPanel`.
/// Supports:
/// - **`.liquid`**: Native macOS 26+ `NSGlassEffectView` (real optical refraction, falls back to Frosted on macOS 15.x).
/// - **`.frosted`**: Classic `NSVisualEffectView` (`.hudWindow`, `state = .active`, `blendingMode = .behindWindow`).
struct NotchLiquidGlassSurface: View {
    let shape: NotchShape
    let isDark: Bool
    let intensity: Double
    let maskTopEdge: Bool
    var mode: GlassEffectMode = .frosted
    var showSpecularRim: Bool = true

    var body: some View {
        let tokens = LiquidGlassOpticalTokens(intensity: intensity, isDark: isDark)
        let usesNativeLiquid: Bool = {
            if #available(macOS 26.0, *) {
                return mode == .liquid
            }
            return false
        }()

        ZStack {
            if mode == .liquid, #available(macOS 26.0, *) {
                // Push NSGlassEffectView's top rounded corners above the top bezel when attached
                // so Classic/Micro stay razor-flush against the screen edge with zero lifting gap.
                let topBleed: CGFloat = maskTopEdge ? max(24, shape.bottomCornerRadius + 4) : 0
                // In Liquid mode, `intensity` (20%–100%) represents Glass Opacity:
                // 20% = clearest crystal refraction, 100% = most solid adaptive wash.
                let washStrength = max(0.0, min(1.0, (intensity - 0.2) / 0.8))

                NativeGlassEffectBackground(
                    isDark: isDark,
                    intensity: intensity,
                    cornerRadius: shape.bottomCornerRadius
                )
                .id("\(mode.rawValue)-\(isDark)")
                .padding(.top, -topBleed)

                // Subtle adaptive wash applied consistently across collapsed, peeking, and expanded states.
                (isDark
                    ? Color.black.opacity(0.04 + washStrength * 0.48)
                    : Color.white.opacity(0.03 + washStrength * 0.41))
                    .allowsHitTesting(false)
            } else {
                // Layer 1: Active behind-window compositor blur (no redundant inner clipShape —
                // NotchShellView clips once at the shell perimeter for lag-free shape morphing).
                VisualEffectBackground(
                    material: tokens.material,
                    blendingMode: .behindWindow,
                    state: .active,
                    appearanceName: tokens.appearanceName
                )
                .opacity(tokens.backdropOpacity)

                // Layer 2: Adaptive Dark/Light depth & tint wash driven smoothly by 20%–100% Glass Tint.
                tokens.depthWashColor
                    .allowsHitTesting(false)

                tokens.tintFillColor
                    .allowsHitTesting(false)
            }

            if showSpecularRim && !usesNativeLiquid {
                // Layer 3: Inner glass thickness contour (0.75pt), masked at top bezel when attached.
                if maskTopEdge {
                    NotchOpenOutlineShape(shape: shape, inset: 1.1)
                        .stroke(
                            tokens.innerThicknessColor,
                            style: StrokeStyle(lineWidth: 0.75, lineCap: .round, lineJoin: .round)
                        )
                        .allowsHitTesting(false)

                    // Layer 4: Diagonal specular rim catch-light without top-bezel horizontal line leak.
                    NotchOpenOutlineShape(shape: shape, inset: 0.45)
                        .stroke(
                            tokens.specularRimGradient,
                            style: StrokeStyle(lineWidth: 0.9, lineCap: .round, lineJoin: .round)
                        )
                        .allowsHitTesting(false)
                } else {
                    shape
                        .inset(by: 0.75)
                        .strokeBorder(tokens.innerThicknessColor, lineWidth: 0.75)
                        .allowsHitTesting(false)

                    shape
                        .strokeBorder(tokens.specularRimGradient, lineWidth: 0.9)
                        .allowsHitTesting(false)
                }
            }
        }
    }
}

/// Reusable Liquid Glass card `ViewModifier` for Preferences containers and module cards.
struct LiquidGlassCard: ViewModifier {
    var cornerRadius: CGFloat = 16
    let isDark: Bool
    let intensity: Double
    var isEnabled: Bool = true
    var includeShadow: Bool = true

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if isEnabled {
            content
                .background(
                    LiquidGlassSurface(
                        shape: shape,
                        isDark: isDark,
                        intensity: intensity,
                        includeOuterShadow: includeShadow
                    )
                )
                .clipShape(shape)
        } else {
            content
                .background(
                    shape
                        .fill(Color.secondary.opacity(0.08))
                        .overlay(
                            shape.strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                        )
                )
                .clipShape(shape)
        }
    }
}

extension View {
    func liquidGlassCard(
        cornerRadius: CGFloat = 16,
        isDark: Bool,
        intensity: Double,
        isEnabled: Bool = true,
        includeShadow: Bool = true
    ) -> some View {
        modifier(
            LiquidGlassCard(
                cornerRadius: cornerRadius,
                isDark: isDark,
                intensity: intensity,
                isEnabled: isEnabled,
                includeShadow: includeShadow
            )
        )
    }
}
