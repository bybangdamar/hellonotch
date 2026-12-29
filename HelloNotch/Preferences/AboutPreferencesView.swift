import AppKit
import Foundation
import SwiftUI

struct AboutPreferencesView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var updaterController: UpdaterController
    @Environment(\.colorScheme) private var colorScheme
    @State private var showLicenseSheet = false

    private var effectiveIsDark: Bool {
        switch settings.skinMode {
        case .dark: return true
        case .light: return false
        case .auto: return colorScheme == .dark
        }
    }

    private var glassIntensity: Double {
        Double(min(5, max(1, settings.liquidGlassTintLevel))) * 0.2
    }

    private var shortVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.3"
    }

    private var buildVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "4"
    }

    private let macOSPrimaryBlue = Color(red: 0.039, green: 0.518, blue: 1.0)

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header Row: App Icon + Name/Version on left, Check for Updates button on right
            HStack(spacing: 14) {
                Image(nsImage: AppIconHelper.image)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: .black.opacity(0.22), radius: 6, y: 2)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Hello Notch")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                    Text("Version \(shortVersion) (\(buildVersion))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if let status = updaterController.lastStatusMessage {
                        HStack(spacing: 4) {
                            Image(systemName: updaterController.lastStatusIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(status)
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .foregroundStyle(updaterController.lastStatusIsError ? Color.orange : Color(red: 0.25, green: 0.78, blue: 0.58))
                        .padding(.top, 1)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .animation(.easeOut(duration: 0.18), value: updaterController.lastStatusMessage)

                Spacer()

                Button {
                    updaterController.checkForUpdates()
                } label: {
                    HStack(spacing: 6) {
                        if updaterController.isCheckingForUpdates {
                            ProgressView()
                                .controlSize(.mini)
                                .colorInvert()
                                .brightness(1.0)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        Text(updaterController.isCheckingForUpdates ? "Checking..." : "Check for Updates")
                            .font(.system(size: 12.5, weight: .semibold))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }
                .buttonStyle(HoverCapsuleButtonStyle(
                    normalBackground: macOSPrimaryBlue,
                    hoverBackground: macOSPrimaryBlue.opacity(0.86),
                    normalForeground: .white,
                    hoverForeground: .white
                ))
                .disabled(updaterController.isCheckingForUpdates)
                .help("Check GitHub Releases for a newer version of Hello Notch")
            }

            // Description & Offline Badge Card
            VStack(alignment: .leading, spacing: 12) {
                Text("A native macOS utility that turns your MacBook notch into a fast, customizable productivity hub — right from the top of your screen.")
                    .font(.system(size: 13))
                    .foregroundStyle(.primary.opacity(0.86))
                    .lineSpacing(3)

                HStack(spacing: 6) {
                    Image(systemName: "checkmark.shield")
                        .font(.system(size: 11.5, weight: .semibold))
                    Text("100% Offline • Zero Telemetry")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .foregroundStyle(Color(red: 0.25, green: 0.78, blue: 0.58))
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(Color(red: 0.20, green: 0.72, blue: 0.52).opacity(0.10))
                        .overlay(
                            Capsule()
                                .strokeBorder(Color(red: 0.20, green: 0.72, blue: 0.52).opacity(0.32), lineWidth: 0.75)
                        )
                )
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .liquidGlassCard(
                cornerRadius: 16,
                isDark: effectiveIsDark,
                intensity: glassIntensity,
                isEnabled: settings.liquidGlassEnabled
            )

            // Links & Socials Grouped Card
            VStack(spacing: 0) {
                aboutListRow(
                    title: "Report a Bug",
                    icon: "ladybug",
                    url: "https://github.com/bybangdamar/hellonotch/issues/new?labels=bug&title=Bug+Report%3A+"
                )

                Divider()
                    .opacity(0.45)

                aboutListRow(
                    title: "Request a Feature",
                    icon: "lightbulb",
                    url: "https://github.com/bybangdamar/hellonotch/issues/new?labels=enhancement&title=Feature+Request%3A+"
                )

                Divider()
                    .opacity(0.45)

                aboutListRow(
                    title: "Source Code on GitHub",
                    icon: "chevron.left.forwardslash.chevron.right",
                    url: "https://github.com/bybangdamar/hellonotch"
                )

                Divider()
                    .opacity(0.45)

                HStack(spacing: 10) {
                    (
                        Text("Get more useful apps at ")
                            .foregroundColor(.secondary)
                        + Text("@bybangdamar")
                            .foregroundColor(.primary)
                            .fontWeight(.semibold)
                    )
                    .font(.system(size: 12.5))

                    Spacer()

                    HStack(spacing: 8) {
                        socialIconButton(
                            assetName: "SocialTikTok",
                            helpText: "TikTok (@bybangdamar)",
                            url: "https://www.tiktok.com/@bybangdamar"
                        )
                        socialIconButton(
                            assetName: "SocialInstagram",
                            helpText: "Instagram (@bybangdamar)",
                            url: "https://www.instagram.com/bybangdamar"
                        )
                        socialIconButton(
                            assetName: "SocialYouTube",
                            helpText: "YouTube (@bybangdamar)",
                            url: "https://www.youtube.com/@bybangdamar"
                        )
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 11)

                Divider()
                    .opacity(0.45)

                Button {
                    showLicenseSheet = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "doc.text")
                            .font(.system(size: 13.5, weight: .regular))
                            .foregroundStyle(.secondary)
                            .frame(width: 18, alignment: .center)

                        Text("License")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.primary)

                        Spacer()

                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary.opacity(0.75))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(AboutListRowButtonStyle())
            }
            .liquidGlassCard(
                cornerRadius: 16,
                isDark: effectiveIsDark,
                intensity: glassIntensity,
                isEnabled: settings.liquidGlassEnabled
            )

            Spacer(minLength: 0)

            // Quit App button pinned to bottom-right
            HStack {
                Spacer()

                Button {
                    DispatchQueue.main.async {
                        NotchNativeAlert.confirm(
                            title: "Quit Hello Notch?",
                            message: "Hello Notch will close and pause your Shelf, Clipboard, Timers, Prayer Times, Hydration reminders, and Battery alerts.",
                            confirmTitle: "Quit Hello Notch"
                        ) {
                            AppDelegate.requestExplicitQuit()
                        }
                    }
                } label: {
                    Label("Quit App", systemImage: "power")
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 7)
                        .overlay(
                            Capsule()
                                .strokeBorder(Color.red.opacity(0.32), lineWidth: 0.75)
                        )
                }
                .buttonStyle(HoverCapsuleButtonStyle(
                    normalBackground: Color.red.opacity(0.10),
                    hoverBackground: Color.red.opacity(0.85),
                    normalForeground: Color(red: 0.96, green: 0.42, blue: 0.38),
                    hoverForeground: .white
                ))
                .help("Quit Hello Notch (Cmd+Q is disabled)")
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .sheet(isPresented: $showLicenseSheet) {
            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("License")
                            .font(.system(size: 16, weight: .semibold))
                        Text("Open-source licenses and third-party software notices")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        showLicenseSheet = false
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.primary.opacity(0.75))
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(HoverCircleIconButtonStyle(
                        normalBackground: Color.primary.opacity(0.08),
                        hoverBackground: Color.primary.opacity(0.18)
                    ))
                    .keyboardShortcut(.cancelAction)
                    .help("Close")
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)

                Divider()

                LicensePreferencesView(settings: settings)
            }
            .frame(width: 540, height: 500)
        }
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Color.secondary.opacity(0.08))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.75)
            )
    }

    private func aboutListRow(title: String, icon: String, url: String) -> some View {
        Button {
            openURL(url)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 13.5, weight: .regular))
                    .foregroundStyle(.secondary)
                    .frame(width: 18, alignment: .center)

                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary)

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary.opacity(0.75))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(AboutListRowButtonStyle())
    }

    private func socialIconButton(assetName: String, helpText: String, url: String) -> some View {
        Button {
            openURL(url)
        } label: {
            Image(assetName)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 14, height: 14)
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75)
                )
        }
        .buttonStyle(SocialSquareButtonStyle())
        .help(helpText)
    }

    private func openURL(_ string: String) {
        guard let url = URL(string: string) else { return }
        NSWorkspace.shared.open(url)
    }
}

private struct AboutListRowButtonStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                isHovered
                    ? Color.primary.opacity(configuration.isPressed ? 0.10 : 0.05)
                    : Color.clear
            )
            .onHover { hovering in
                guard hovering != isHovered else { return }
                isHovered = hovering
                if hovering {
                    NSCursor.pointingHand.push()
                } else {
                    NSCursor.pop()
                }
            }
            .onDisappear {
                if isHovered {
                    isHovered = false
                    NSCursor.pop()
                }
            }
    }
}

private struct SocialSquareButtonStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color.primary.opacity(isHovered ? 1.0 : 0.82))
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(isHovered ? 0.14 : 0.06))
            )
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .animation(.easeOut(duration: 0.12), value: isHovered)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
            .onHover { hovering in
                guard hovering != isHovered else { return }
                isHovered = hovering
                if hovering {
                    NSCursor.pointingHand.push()
                } else {
                    NSCursor.pop()
                }
            }
            .onDisappear {
                if isHovered {
                    isHovered = false
                    NSCursor.pop()
                }
            }
    }
}
