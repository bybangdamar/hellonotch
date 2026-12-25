import AppKit
import Foundation
import SwiftUI

struct AboutPreferencesView: View {
    @ObservedObject var updaterController: UpdaterController

    private var shortVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.1"
    }

    private var buildVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }

    var body: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 4)

            // Header: Icon, Name, Version
            VStack(spacing: 10) {
                Image(nsImage: AppIconHelper.image)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 78, height: 78)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .shadow(color: .black.opacity(0.24), radius: 8, y: 3)

                VStack(spacing: 2) {
                    Text("Hello Notch")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                    Text("Version \(shortVersion) (\(buildVersion))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Button {
                    updaterController.checkForUpdates()
                } label: {
                    Label("Check for Updates...", systemImage: "arrow.triangle.2.circlepath")
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                }
                .buttonStyle(HoverCapsuleButtonStyle(
                    normalBackground: Color.accentColor.opacity(0.18),
                    hoverBackground: Color.accentColor,
                    normalForeground: Color.accentColor,
                    hoverForeground: .white
                ))
                .disabled(!updaterController.canCheckForUpdates)
                .help("Check GitHub Releases for a newer version of Hello Notch")
            }

            // Concise description & privacy note
            VStack(spacing: 6) {
                Text("A native macOS utility that turns your MacBook notch into a fast, customizable productivity hub — right from the top of your screen.")
                    .font(.callout)
                    .foregroundStyle(.primary.opacity(0.88))
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)

                Text("All workspace features run offline. Network access is used solely for optional GitHub updates via Sparkle. Zero telemetry.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 28)

            // Redesigned Links & Support Card
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    aboutLinkButton(
                        title: "Report Bug",
                        icon: "ladybug.fill",
                        url: "https://github.com/bybangdamar/hellonotch/issues"
                    )
                    aboutLinkButton(
                        title: "GitHub",
                        icon: "chevron.left.forwardslash.chevron.right",
                        url: "https://github.com/bybangdamar/hellonotch"
                    )
                }

                Divider()
                    .opacity(0.5)

                VStack(spacing: 6) {
                    Text("Got an idea for Hello Notch? Say hi to @bybangdamar")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)

                    HStack(spacing: 8) {
                        aboutLinkButton(
                            title: "TikTok",
                            icon: "music.note",
                            url: "https://www.tiktok.com/@bybangdamar"
                        )
                        aboutLinkButton(
                            title: "Instagram",
                            icon: "camera",
                            url: "https://www.instagram.com/bybangdamar"
                        )
                        aboutLinkButton(
                            title: "YouTube",
                            icon: "play.rectangle.fill",
                            url: "https://www.youtube.com/@bybangdamar"
                        )
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: 400)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.secondary.opacity(0.08))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.75)
                    )
            )

            // Quit button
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
                Label("Quit Hello Notch", systemImage: "power")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(minWidth: 160)
                    .padding(.vertical, 7)
            }
            .buttonStyle(HoverCapsuleButtonStyle(
                normalBackground: Color.secondary.opacity(0.14),
                hoverBackground: Color.red.opacity(0.85),
                normalForeground: .primary.opacity(0.9),
                hoverForeground: .white
            ))
            .help("Quit Hello Notch (Cmd+Q is disabled)")

            Text("Updates powered by [Sparkle 2](https://github.com/sparkle-project/Sparkle) (MIT License).")
                .font(.caption2)
                .foregroundStyle(.secondary.opacity(0.85))
                .multilineTextAlignment(.center)

            Spacer(minLength: 4)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func aboutLinkButton(title: String, icon: String, url: String) -> some View {
        Button {
            openURL(url)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .buttonStyle(HoverCapsuleButtonStyle(
            normalBackground: Color.primary.opacity(0.07),
            hoverBackground: Color.primary.opacity(0.16),
            normalForeground: .primary.opacity(0.9),
            hoverForeground: .primary
        ))
    }

    private func openURL(_ string: String) {
        guard let url = URL(string: string) else { return }
        NSWorkspace.shared.open(url)
    }
}
