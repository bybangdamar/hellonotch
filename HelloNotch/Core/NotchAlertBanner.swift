import AppKit
import SwiftUI

struct NotchAlertBanner: View {
    let icon: String
    let tint: Color
    let title: String
    let subtitle: String
    let primaryTitle: String?
    let primaryAction: (() -> Void)?
    let dismissAction: () -> Void

    init(
        icon: String,
        tint: Color,
        title: String,
        subtitle: String,
        primaryTitle: String? = nil,
        primaryAction: (() -> Void)? = nil,
        dismissAction: @escaping () -> Void
    ) {
        self.icon = icon
        self.tint = tint
        self.title = title
        self.subtitle = subtitle
        self.primaryTitle = primaryTitle
        self.primaryAction = primaryAction
        self.dismissAction = dismissAction
    }

    @State private var isPulsing = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDarkSurface = colorScheme == .dark
        let palette = NotchAccentPalette.resolve(tint: tint, darkSurface: isDarkSurface)
        let accentTint = palette.accent

        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(accentTint)
                .frame(width: 26, height: 26)
                .background(
                    Circle()
                        .fill(accentTint.opacity(0.18))
                )

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.primary.opacity(0.68))
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            HStack(spacing: 6) {
                if let primaryTitle, let primaryAction {
                    Button(action: primaryAction) {
                        Text(primaryTitle)
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 4)
                            .overlay(
                                Capsule()
                                    .strokeBorder(palette.buttonBorder, lineWidth: palette.buttonBorder == .clear ? 0 : 0.75)
                            )
                    }
                    .buttonStyle(HoverCapsuleButtonStyle(
                        normalBackground: palette.buttonFill.opacity(0.92),
                        hoverBackground: palette.buttonFill,
                        normalForeground: palette.buttonForeground,
                        hoverForeground: palette.buttonForeground
                    ))
                }

                Button(action: dismissAction) {
                    Text("Dismiss")
                        .font(.system(size: 11, weight: .medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                }
                .buttonStyle(HoverCapsuleButtonStyle(
                    normalBackground: Color.primary.opacity(0.08),
                    hoverBackground: Color.primary.opacity(0.18),
                    normalForeground: .primary.opacity(0.86),
                    hoverForeground: .primary
                ))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(tint.opacity(isPulsing ? 0.14 : 0.08))
                .shadow(color: tint.opacity(isPulsing ? 0.55 : 0.20), radius: isPulsing ? 12 : 5, x: 0, y: 0)
        )
        .onAppear {
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                isPulsing = true
            }
        }
        .onDisappear {
            isPulsing = false
        }
        .transition(.opacity.combined(with: .move(edge: .top)))
    }
}

struct NotchCompletionView: View {
    let icon: String
    var iconAssetName: String? = nil
    var iconNSImage: NSImage? = nil
    let tint: Color
    let title: String
    let subtitlePrefix: String
    let subtitleHighlight: String
    let subtitleSuffix: String
    let primaryTitle: String
    var primaryForeground: Color? = nil
    var dismissTitle: String = "Dismiss"
    let primaryAction: () -> Void
    let dismissAction: () -> Void

    @State private var isPulsing = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDarkSurface = colorScheme == .dark
        let palette = NotchAccentPalette.resolve(tint: tint, darkSurface: isDarkSurface)
        let accentTint = palette.accent

        ZStack {
            // Ambient radial spotlight glow matching module's glow preset
            RadialGradient(
                gradient: Gradient(colors: [
                    palette.ambient.opacity(isPulsing ? 0.26 : 0.16),
                    palette.ambient.opacity(isPulsing ? 0.09 : 0.04),
                    Color.clear
                ]),
                center: .center,
                startRadius: 6,
                endRadius: 210
            )
            .allowsHitTesting(false)

            VStack(spacing: 10) {
                // Squircle icon badge
                if let iconNSImage {
                    Image(nsImage: iconNSImage)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 44, height: 44)
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .shadow(color: palette.ambient.opacity(isPulsing ? 0.45 : 0.18), radius: isPulsing ? 12 : 6)
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(accentTint.opacity(0.16))
                            .overlay(
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .strokeBorder(accentTint.opacity(0.45), lineWidth: 1)
                            )
                        if let iconAssetName {
                            Image(iconAssetName)
                                .renderingMode(.template)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 24, height: 18)
                                .foregroundStyle(accentTint)
                        } else {
                            Image(systemName: icon)
                                .font(.system(size: 19, weight: .semibold))
                                .foregroundStyle(accentTint)
                        }
                    }
                    .frame(width: 44, height: 44)
                    .shadow(color: palette.ambient.opacity(isPulsing ? 0.45 : 0.18), radius: isPulsing ? 12 : 6)
                }

                VStack(spacing: 4) {
                    Text(title)
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)

                    (
                        Text(subtitlePrefix)
                            .foregroundColor(.primary.opacity(0.58))
                        + Text(subtitleHighlight)
                            .foregroundColor(accentTint)
                            .fontWeight(.bold)
                        + Text(subtitleSuffix)
                            .foregroundColor(.primary.opacity(0.58))
                    )
                    .font(.system(size: 11.5, weight: .regular))
                    .multilineTextAlignment(.center)
                }

                HStack(spacing: 10) {
                    let resolvedPrimaryForeground = primaryForeground ?? palette.buttonForeground
                    Button(action: primaryAction) {
                        Text(primaryTitle)
                            .font(.system(size: 12, weight: .bold))
                            .padding(.horizontal, 20)
                            .padding(.vertical, 7)
                            .overlay(
                                Capsule()
                                    .strokeBorder(palette.buttonBorder, lineWidth: palette.buttonBorder == .clear ? 0 : 0.75)
                            )
                    }
                    .buttonStyle(HoverCapsuleButtonStyle(
                        normalBackground: palette.buttonFill.opacity(0.95),
                        hoverBackground: palette.buttonFill,
                        normalForeground: resolvedPrimaryForeground,
                        hoverForeground: resolvedPrimaryForeground
                    ))

                    Button(action: dismissAction) {
                        Text(dismissTitle)
                            .font(.system(size: 12, weight: .semibold))
                            .padding(.horizontal, 18)
                            .padding(.vertical, 7)
                            .overlay(
                                Capsule()
                                    .strokeBorder(Color.primary.opacity(0.16), lineWidth: 0.75)
                            )
                    }
                    .buttonStyle(HoverCapsuleButtonStyle(
                        normalBackground: Color.primary.opacity(0.08),
                        hoverBackground: Color.primary.opacity(0.16),
                        normalForeground: .primary.opacity(0.92),
                        hoverForeground: .primary
                    ))
                }
                .padding(.top, 2)
            }
            .padding(.horizontal, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                isPulsing = true
            }
        }
        .onDisappear {
            isPulsing = false
        }
        .transition(.opacity.combined(with: .scale(scale: 0.96)))
    }
}
