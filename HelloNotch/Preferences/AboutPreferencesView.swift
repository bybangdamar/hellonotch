import AppKit
import Foundation
import SwiftUI

struct AboutPreferencesView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var updaterController: UpdaterController
    @Environment(\.colorScheme) private var colorScheme
    @State private var showLicenseSheet = false
    @State private var showTermsSheet = false
    @State private var dismissedUpdateBanner = false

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

    private var lastUpdatedLabel: String {
        let targetURL = Bundle.main.executableURL ?? Bundle.main.bundleURL
        let attrs = try? FileManager.default.attributesOfItem(atPath: targetURL.path)
        let date = (attrs?[.modificationDate] as? Date) ?? (attrs?[.creationDate] as? Date) ?? Date()
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMM d, yyyy"
        return "Updated \(formatter.string(from: date))"
    }

    private let macOSPrimaryBlue = Color(red: 0.039, green: 0.518, blue: 1.0)

    private var isShowingUpdateBanner: Bool {
        updaterController.hasAvailableUpdate
            && !dismissedUpdateBanner
            && updaterController.availableUpdateVersion != nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
            // Header Row: App Icon + Name/Version on left, Check for Updates button on right
            HStack(spacing: 14) {
                Image(nsImage: AppIconHelper.image)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: .black.opacity(0.22), radius: 6, y: 2)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("Hello Notch")
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                        Text("v\(shortVersion) (\(buildVersion))")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }

                    if !isShowingUpdateBanner,
                       let status = updaterController.lastStatusMessage,
                       !updaterController.hasAvailableUpdate {
                        if updaterController.lastStatusIsError {
                            HStack(spacing: 4) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: 10.5, weight: .semibold))
                                Text(status)
                                    .font(.system(size: 11.5, weight: .medium))
                            }
                            .foregroundStyle(Color.orange)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        } else {
                            HStack(spacing: 4) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 11, weight: .semibold))
                                Text(status)
                                    .font(.system(size: 12, weight: .medium))
                            }
                            .foregroundStyle(Color(red: 0.25, green: 0.78, blue: 0.58))
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    } else {
                        Text(lastUpdatedLabel)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                }
                .animation(.easeOut(duration: 0.18), value: updaterController.lastStatusMessage)

                Spacer()

                if !isShowingUpdateBanner {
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
            }

            if updaterController.hasAvailableUpdate,
               !dismissedUpdateBanner,
               let availableVersion = updaterController.availableUpdateVersion {
                updateAvailableBanner(version: availableVersion)
            }

            // Description & Offline Badge Card
            VStack(alignment: .leading, spacing: 12) {
                Text("A native macOS utility that turns your MacBook notch into a fast, customizable productivity hub — right from the top of your screen.")
                    .font(.system(size: 13))
                    .foregroundStyle(.primary.opacity(0.86))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)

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

            // Updates Preferences Section
            VStack(alignment: .leading, spacing: 6) {
                Text("UPDATES")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)

                VStack(spacing: 0) {
                    HStack {
                        Text("Automatically check for updates")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.primary)
                        Spacer()
                        Toggle("", isOn: $updaterController.automaticallyChecksForUpdates)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)

                    Divider()
                        .opacity(0.45)

                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Automatically download updates")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.primary)
                            Text("Recommended off when using tethered or limited connections.")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("", isOn: $updaterController.automaticallyDownloadsUpdates)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                            .disabled(!updaterController.automaticallyChecksForUpdates)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)

                    Divider()
                        .opacity(0.45)

                    HStack {
                        Text("Show update banner in Mini Notch")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.primary)
                        Spacer()
                        Toggle("", isOn: $settings.showUpdateBannerInMiniNotch)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)

                    if settings.showUpdateBannerInMiniNotch {
                        Divider()
                            .opacity(0.45)

                        HStack {
                            Text("Update glow color")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.primary)
                            Spacer()
                            Picker("", selection: Binding(
                                get: { settings.updateGlowColor },
                                set: { newValue in
                                    guard newValue != settings.updateGlowColor else { return }
                                    DispatchQueue.main.async {
                                        settings.updateGlowColor = newValue
                                    }
                                }
                            )) {
                                ForEach(GlowColorPreset.allCases) { preset in
                                    Text(preset.displayName).tag(preset)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .fixedSize()
                            .pointerOnHover()
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                    }
                }
                .liquidGlassCard(
                    cornerRadius: 16,
                    isDark: effectiveIsDark,
                    intensity: glassIntensity,
                    isEnabled: settings.liquidGlassEnabled
                )
            }

            // Support & Legal Section
            VStack(alignment: .leading, spacing: 6) {
                Text("SUPPORT & LEGAL")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)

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

                Divider()
                    .opacity(0.45)

                Button {
                    showTermsSheet = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "hand.raised")
                            .font(.system(size: 13.5, weight: .regular))
                            .foregroundStyle(.secondary)
                            .frame(width: 18, alignment: .center)

                        Text("Terms of Service & Privacy Policy")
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

                    AboutSocialLinksRow()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
            }
            .liquidGlassCard(
                cornerRadius: 16,
                isDark: effectiveIsDark,
                intensity: glassIntensity,
                isEnabled: settings.liquidGlassEnabled
            )
            }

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
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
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
        .sheet(isPresented: $showTermsSheet) {
            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Terms of Service & Privacy Policy")
                            .font(.system(size: 16, weight: .semibold))
                        Text("Effective December 30, 2026")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        showTermsSheet = false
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

                TermsAndPrivacyView(settings: settings)
            }
            .frame(width: 560, height: 540)
        }
    }

    private func updateAvailableBanner(version: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Hello Notch v\(version) is available")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.primary)

                Text(updaterController.availableUpdateNotes ?? "A new version is ready to install.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .lineSpacing(2)
            }

            HStack(spacing: 8) {
                Button {
                    updaterController.skipCurrentUpdate()
                } label: {
                    Text("Skip This Version")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .pointerOnHover()

                Spacer(minLength: 0)

                Button {
                    withAnimation(.easeOut(duration: 0.18)) {
                        dismissedUpdateBanner = true
                    }
                } label: {
                    Text("Later")
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                }
                .buttonStyle(HoverCapsuleButtonStyle(
                    normalBackground: Color.primary.opacity(0.08),
                    hoverBackground: Color.primary.opacity(0.16),
                    normalForeground: .primary.opacity(0.88),
                    hoverForeground: .primary
                ))

                Button {
                    updaterController.installAvailableUpdate()
                } label: {
                    Text("Update Now")
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                }
                .buttonStyle(HoverCapsuleButtonStyle(
                    normalBackground: macOSPrimaryBlue,
                    hoverBackground: macOSPrimaryBlue.opacity(0.86),
                    normalForeground: .white,
                    hoverForeground: .white
                ))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlassCard(
            cornerRadius: 16,
            isDark: effectiveIsDark,
            intensity: glassIntensity,
            isEnabled: settings.liquidGlassEnabled
        )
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

private struct AboutSocialLinksRow: View {
    var body: some View {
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

    private func socialIconButton(assetName: String, helpText: String, url: String) -> some View {
        Button {
            guard let target = URL(string: url) else { return }
            NSWorkspace.shared.open(target)
        } label: {
            Image(assetName)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 14, height: 14)
                .frame(width: 30, height: 30)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75)
                )
        }
        .buttonStyle(SocialSquareButtonStyle())
        .help(helpText)
    }
}

private struct TermsAndPrivacyView: View {
    @ObservedObject var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme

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

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Metadata & Contact Card (no duplicate title or effective date)
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("**Application:** Hello Notch (macOS)")
                        Text("**Developer:** Bang Damar")
                    }
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)

                    Spacer(minLength: 8)

                    AboutSocialLinksRow()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .liquidGlassCard(
                    cornerRadius: 12,
                    isDark: effectiveIsDark,
                    intensity: glassIntensity,
                    isEnabled: settings.liquidGlassEnabled
                )

                // Terms of Service
                policyCard(title: "Terms of Service") {
                    markdownText("By downloading, installing, or using **Hello Notch**, you agree to the following terms:")

                    sectionHeading("1. License to Use")
                    markdownText("You are granted a personal, non-exclusive, non-transferable license to install and use Hello Notch on macOS devices you own or control, subject to these Terms.")

                    sectionHeading("2. Acceptable Use")
                    markdownText("You agree not to:")
                    bulletItem("Redistribute, resell, sublicense, or modify Hello Notch without prior written permission.")
                    bulletItem("Use the **Scan to Send** feature to transfer unlawful, harmful, or unauthorized content across networks you do not have permission to use.")

                    sectionHeading("3. Intellectual Property")
                    markdownText("The Hello Notch name, branding, original UI designs, source code, and bundled original assets are the intellectual property of the developer. Third-party open-source components (such as **Sparkle 2**) and fonts remain governed by their respective licenses, as listed in **About › License**.")

                    sectionHeading("4. Disclaimer of Warranties")
                    markdownText("Hello Notch is provided **\"as is\"** and **\"as available\"**, without warranties of any kind, express or implied, including fitness for a particular purpose, uninterrupted operation, or error-free performance. Local Wi-Fi transfer reliability depends on your network configuration (e.g., routers with AP/client isolation may block local connections).")

                    sectionHeading("5. Limitation of Liability")
                    markdownText("To the maximum extent permitted by applicable law, the developer shall not be liable for any indirect, incidental, or consequential damages, including data loss, interruption of work, or issues arising from the use of third-party services (such as LRCLIB or iTunes Search API) or local file transfers.")

                    sectionHeading("6. Updates & Changes to These Terms")
                    markdownText("Hello Notch may receive feature updates, bug fixes, or security improvements over time. These Terms and Privacy Policy may be updated as the application evolves; the latest effective date is shown in the header above.")

                    sectionHeading("7. Contact")
                    markdownText("If you have questions regarding these Terms or Privacy practices, reach out via the **@bybangdamar** social buttons at the top of this page.")
                }

                // Privacy Policy
                policyCard(title: "Privacy Policy") {
                    markdownText("Hello Notch is built with an **offline-first, privacy-by-design** philosophy. The app does not require an account, does not display ads, and does **not** include telemetry, analytics, crash-tracking SDKs, or user profiling.")

                    sectionHeading("1. Data Stored Locally on Your Mac")
                    markdownText("All personal data and preferences generated while using Hello Notch stay exclusively on your device:")
                    bulletItem("**Application Data:** Settings, Clipboard history, Teleprompter scripts, Prayer Times preferences, Timers, Hydration logs, Music playback history, and cached lyrics are stored locally inside `~/Library/Application Support/Hello Notch/` with strict owner-only POSIX permissions (`0700` for directories, `0600` for files).")
                    bulletItem("**Received Files (Scan to Send / Local Wi-Fi Receive):** Files sent from your nearby devices over your local Wi-Fi network are saved directly to `~/Documents/Hello Notch/` (sorted into `image`, `document`, `music`, `video`, and `other`). No files pass through any cloud or third-party server.")
                    bulletItem("**Data Removal:** You can clear Clipboard history, Music history, and Lyrics cache anytime inside **Preferences**, or remove all stored data by deleting `~/Library/Application Support/Hello Notch/`.")

                    sectionHeading("2. Optional macOS Permissions")
                    markdownText("Hello Notch only uses permissions directly required by features you choose to activate:")
                    bulletItem("**Camera (`Mirror` module):** Accessed strictly on demand while the Mirror view is open. Video frames are processed locally and are never recorded or uploaded unless you explicitly capture and save a photo.")
                    bulletItem("**Local Network (`Scan to Send` / `Wi-Fi Transfer`):** Used only while you manually start a receive session to create a temporary, token-protected local HTTP server on your Wi-Fi network. Stopping the session, locking your screen, putting your Mac to sleep, or hitting the inactivity timeout terminates the server immediately.")
                    bulletItem("**Media Playback Metadata (`Music` module):** Read locally on your Mac to display the currently playing track, artwork, and playback controls.")

                    sectionHeading("3. Optional Network Requests (Third-Party Services)")
                    markdownText("Hello Notch works offline by default. External network connections occur only in the following cases:")
                    bulletItem("**Synced Lyrics (`LRCLIB`):** If you enable **Online Synced Lyrics** (opt-in) or use **Manual Search Lyrics**, Hello Notch sends the normalized artist, track title, and track duration to `https://lrclib.net` solely to fetch lyrics.")
                    bulletItem("**High-Res Artwork Fallback (`iTunes Search API`):** When Online Synced Lyrics is enabled and a browser provides a missing or low-resolution thumbnail, Hello Notch may send the normalized artist and track title to `https://itunes.apple.com/search` to fetch a higher-resolution cover image.")
                    bulletItem("**Auto-Update Checks (`Sparkle 2`):** When **Automatically check for updates** is enabled (default: on), Sparkle checks the app's official `appcast.xml` feed once per week (or when you click **Check for Updates**). No personal files or usage data are transmitted. Updates are downloaded and installed only when you choose to proceed.")
                    markdownText("Please note that third-party services (`lrclib.net`, `itunes.apple.com`, and update hosting) operate under their own privacy policies.")

                    sectionHeading("4. Data Sharing & Selling")
                    markdownText("We do not collect, sell, rent, trade, or share your personal data with third parties.")
                }
            }
            .padding(20)
            .textSelection(.enabled)
        }
    }

    private func policyCard<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13.5, weight: .bold))
                .foregroundStyle(.primary)

            Divider()
                .opacity(0.45)

            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlassCard(
            cornerRadius: 14,
            isDark: effectiveIsDark,
            intensity: glassIntensity,
            isEnabled: settings.liquidGlassEnabled
        )
    }

    private func sectionHeading(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.primary)
            .padding(.top, 4)
    }

    private func markdownText(_ text: String) -> some View {
        Text((try? AttributedString(markdown: text)) ?? AttributedString(text))
            .font(.system(size: 11.5))
            .foregroundStyle(.primary.opacity(0.84))
            .lineSpacing(2.5)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func bulletItem(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Text("•")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.secondary)
            markdownText(text)
        }
        .padding(.leading, 4)
    }
}
