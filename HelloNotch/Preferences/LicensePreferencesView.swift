import AppKit
import Foundation
import SwiftUI

struct LicensePreferencesView: View {
    @ObservedObject var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @State private var showSparkleLicenseText = false
    @State private var showMediaAdapterLicenseText = false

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

    private let sparkleMITText = """
    Copyright (c) 2006–2026 Sparkle Project contributors

    Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
    """

    private let mediaRemoteAdapterBSDText = """
    Copyright (c) 2025 Jonas van den Berg

    Redistribution and use in source and binary forms, with or without modification, are permitted provided that the following conditions are met:

    1. Redistributions of source code must retain the above copyright notice, this list of conditions and the following disclaimer.

    2. Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following disclaimer in the documentation and/or other materials provided with the distribution.

    3. Neither the name of the copyright holder nor the names of its contributors may be used to endorse or promote products derived from this software without specific prior written permission.

    THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
    """

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Sparkle 2 Card
                licenseCard(
                    title: "Sparkle 2",
                    badge: "MIT License",
                    version: "v2.11.1",
                    description: "Secure software update framework for macOS applications, used for optional GitHub Releases updates.",
                    linkLabel: "github.com/sparkle-project/Sparkle",
                    linkURLString: "https://github.com/sparkle-project/Sparkle",
                    trailingAction: {
                        Button {
                            withAnimation(.easeInOut(duration: 0.22)) {
                                showSparkleLicenseText.toggle()
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Text(showSparkleLicenseText ? "Hide License Text" : "View License Text")
                                    .font(.system(size: 11.5, weight: .semibold))
                                Image(systemName: showSparkleLicenseText ? "chevron.up" : "chevron.down")
                                    .font(.system(size: 9.5, weight: .semibold))
                            }
                            .foregroundStyle(.primary.opacity(0.88))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .onHover { hovering in
                            if hovering {
                                NSCursor.pointingHand.push()
                            } else {
                                NSCursor.pop()
                            }
                        }
                    },
                    expandedContent: {
                        if showSparkleLicenseText {
                            Text(sparkleMITText)
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                                .lineSpacing(2.5)
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(Color.primary.opacity(0.04))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                                        )
                                )
                                .transition(.opacity)
                        }
                    }
                )

                // mediaremote-adapter Card
                licenseCard(
                    title: "mediaremote-adapter",
                    badge: "BSD 3-Clause",
                    version: "v0.1.0",
                    description: "Lightweight Now Playing adapter enabling Music playback controls on macOS 15.4+ without Automation or Accessibility permissions.",
                    linkLabel: "github.com/ungive/mediaremote-adapter",
                    linkURLString: "https://github.com/ungive/mediaremote-adapter",
                    trailingAction: {
                        Button {
                            withAnimation(.easeInOut(duration: 0.22)) {
                                showMediaAdapterLicenseText.toggle()
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Text(showMediaAdapterLicenseText ? "Hide License Text" : "View License Text")
                                    .font(.system(size: 11.5, weight: .semibold))
                                Image(systemName: showMediaAdapterLicenseText ? "chevron.up" : "chevron.down")
                                    .font(.system(size: 9.5, weight: .semibold))
                            }
                            .foregroundStyle(.primary.opacity(0.88))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .onHover { hovering in
                            if hovering {
                                NSCursor.pointingHand.push()
                            } else {
                                NSCursor.pop()
                            }
                        }
                    },
                    expandedContent: {
                        if showMediaAdapterLicenseText {
                            Text(mediaRemoteAdapterBSDText)
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                                .lineSpacing(2.5)
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(Color.primary.opacity(0.04))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                                        )
                                )
                                .transition(.opacity)
                        }
                    }
                )

                // Playwrite South Africa Font Card
                licenseCard(
                    title: "Playwrite South Africa",
                    badge: "SIL OFL 1.1",
                    version: nil,
                    description: "Copyright 2023 The Playwrite Project Authors. Used for the cursive \"hello\" intro wordmark under the SIL Open Font License, Version 1.1.",
                    linkLabel: "fonts.google.com/specimen/Playwrite+ZA",
                    linkURLString: "https://fonts.google.com/specimen/Playwrite+ZA"
                )

                // LRCLIB Card
                licenseCard(
                    title: "LRCLIB",
                    badge: "Opt-in Lyrics API",
                    version: nil,
                    description: "Community-powered synced lyrics database queried only when online lyrics are enabled by the user. Results are cached locally for offline reuse with zero telemetry.",
                    linkLabel: "lrclib.net",
                    linkURLString: "https://lrclib.net"
                )

                // Prayer Schedule Data Card
                licenseCard(
                    title: "Indonesia Cities Dataset",
                    badge: "Bundled Offline",
                    version: nil,
                    description: "Offline city coordinates dataset used by the Prayer Times astronomical calculator. No external API calls are made."
                )

                // Apple System Frameworks Card
                licenseCard(
                    title: "Apple System Frameworks",
                    badge: "macOS SDK",
                    version: "macOS 15.6+",
                    description: "Built with native AppKit, SwiftUI, AVFoundation, ImageIO, IOKit, ServiceManagement, and UserNotifications. Icons provided by SF Symbols."
                )

                Spacer(minLength: 8)
            }
            .padding(20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func licenseCard<TrailingAction: View, ExpandedContent: View>(
        title: String,
        badge: String,
        version: String?,
        description: String,
        linkLabel: String? = nil,
        linkURLString: String? = nil,
        @ViewBuilder trailingAction: () -> TrailingAction = { EmptyView() },
        @ViewBuilder expandedContent: () -> ExpandedContent = { EmptyView() }
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header row: Title + optional version chip on left, outlined pill badge on right
            HStack(alignment: .center, spacing: 8) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary)

                if let version {
                    Text(version)
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color.primary.opacity(0.05))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.75)
                                )
                        )
                }

                Spacer()

                Text(badge)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.78))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 4)
                    .background(
                        Capsule()
                            .fill(Color.primary.opacity(0.04))
                            .overlay(
                                Capsule()
                                    .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.75)
                            )
                    )
            }

            // Description
            Text(description)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineSpacing(3)

            // Optional Footer Row: underlined link + trailing toggle
            if linkLabel != nil || TrailingAction.self != EmptyView.self {
                HStack(alignment: .center, spacing: 12) {
                    if let linkLabel, let linkURLString, let url = URL(string: linkURLString) {
                        Button {
                            NSWorkspace.shared.open(url)
                        } label: {
                            HStack(spacing: 3) {
                                Text(linkLabel)
                                    .underline()
                                Image(systemName: "arrow.up.right")
                                    .font(.system(size: 9.5, weight: .semibold))
                            }
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.primary.opacity(0.84))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .onHover { hovering in
                            if hovering {
                                NSCursor.pointingHand.push()
                            } else {
                                NSCursor.pop()
                            }
                        }
                    }

                    Spacer()

                    trailingAction()
                }
                .padding(.top, 4)
            }

            expandedContent()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlassCard(
            cornerRadius: 16,
            isDark: effectiveIsDark,
            intensity: glassIntensity,
            isEnabled: settings.liquidGlassEnabled
        )
    }
}
