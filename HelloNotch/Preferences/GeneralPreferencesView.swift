import Foundation
import SwiftUI

struct GeneralPreferencesView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject private var permissions = PermissionsManager.shared

    var body: some View {
        Form {
            Section("Startup") {
                Toggle("Launch at Login", isOn: Binding(
                    get: { permissions.isLoginItemEnabled },
                    set: { enabled in
                        if enabled {
                            permissions.requestLoginItem()
                        } else {
                            permissions.unregisterLoginItem()
                        }
                    }
                ))
                .pointerOnHover()

                Picker("Default Tab", selection: Binding(
                    get: {
                        settings.visibleBarModules.contains(settings.defaultModule)
                            ? settings.defaultModule
                            : (settings.visibleBarModules.first ?? .shelf)
                    },
                    set: { newValue in
                        settings.defaultModule = newValue
                    }
                )) {
                    ForEach(settings.visibleBarModules) { module in
                        Text(module.title).tag(module)
                    }
                }

                Toggle("Show in Menu Bar", isOn: $settings.showMenuBarIcon)
                    .pointerOnHover()
                    .onChange(of: settings.showMenuBarIcon) { _, _ in
                        NotificationCenter.default.post(name: .notchZoneMenuBarVisibilityChanged, object: nil)
                    }
            }

            if !permissions.isLoginItemEnabled {
                Section {
                    PermissionCardView(kind: .loginItems, embeddedInForm: true)
                }
            }

            Section("Appearance") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Notch Style")
                        .font(.system(size: 13, weight: .medium))

                    HStack(spacing: 10) {
                        ForEach(NotchShapeTheme.allCases) { style in
                            NotchStyleThumbnailCard(
                                style: style,
                                isSelected: settings.notchShapeTheme == style
                            ) {
                                settings.notchShapeTheme = style
                            }
                        }
                    }

                    Text(settings.notchShapeTheme.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)

                HStack {
                    Text("Theme")
                    Spacer()
                    PreferencesSegmentedControl(
                        options: Array(SkinMode.allCases),
                        selection: settings.skinMode,
                        title: \.displayName
                    ) { settings.skinMode = $0 }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Toggle("Glass Effect", isOn: $settings.liquidGlassEnabled)
                        .pointerOnHover()
                    Text("Translucent macOS glass surface for Dark, Light, and Auto modes.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if settings.liquidGlassEnabled {
                        HStack {
                            Text("Glass Style")
                                .font(.system(size: 12.5))
                                .foregroundStyle(.primary.opacity(0.86))
                                .frame(width: 140, alignment: .leading)
                            Spacer()
                            PreferencesSegmentedControl(
                                options: Array(GlassEffectMode.allCases),
                                selection: settings.glassEffectMode,
                                title: \.displayName
                            ) { settings.glassEffectMode = $0 }
                        }
                        .padding(.top, 2)
                        .transition(.opacity)

                        HStack {
                            Text(settings.glassEffectMode == .liquid ? "Glass Opacity" : "Glass Tint")
                                .font(.system(size: 12.5))
                                .foregroundStyle(.primary.opacity(0.86))
                                .frame(width: 140, alignment: .leading)
                            Slider(
                                value: Binding(
                                    get: { Double(min(5, max(1, settings.liquidGlassTintLevel))) },
                                    set: { settings.liquidGlassTintLevel = Int($0.rounded()) }
                                ),
                                in: 1...5,
                                step: 1
                            )
                            Text("\(min(5, max(1, settings.liquidGlassTintLevel)) * 20)%")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .frame(width: 44, alignment: .trailing)
                        }
                        .padding(.top, 2)
                        .transition(.opacity)

                        if settings.glassEffectMode == .liquid {
                            Group {
                                if #available(macOS 26.0, *) {
                                    Text("Uses native macOS Liquid Glass refraction (Control Center style).")
                                } else {
                                    Text("Requires macOS 26+ for optical refraction. Automatically uses Frosted Glass on macOS 15.")
                                }
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .transition(.opacity)
                        }
                    }
                }
                .animation(.spring(response: 0.28, dampingFraction: 0.90), value: settings.liquidGlassEnabled)
                .animation(.spring(response: 0.28, dampingFraction: 0.90), value: settings.glassEffectMode)

                HStack {
                    Text("Notch Height")
                        .frame(width: 140, alignment: .leading)
                    Slider(
                        value: Binding(
                            get: { Double(min(5, max(1, settings.notchHeightLevel))) },
                            set: { settings.notchHeightLevel = Int($0.rounded()) }
                        ),
                        in: 1...5,
                        step: 1
                    )
                    let offset = Int(settings.notchHeightOffset)
                    Text(offset == 0 ? "0px" : String(format: "%+dpx", offset))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }

                Picker("Accent Color", selection: $settings.accentColor) {
                    ForEach(AccentColorPreset.allCases) { preset in
                        Text(preset.displayName).tag(preset)
                    }
                }

                Toggle("Show Border", isOn: $settings.showNotchBorder)
                    .pointerOnHover()

                Toggle("Show Shadow", isOn: $settings.showNotchShadow)
                    .pointerOnHover()
            }

            Section("Glow Effects") {
                Toggle("Show Shadow Glow", isOn: $settings.showNotchShadowGlow)
                    .pointerOnHover()

                if settings.showNotchShadowGlow {
                    Picker("Glow Animation", selection: $settings.glowAnimationStyle) {
                        ForEach(GlowAnimationStyle.allCases) { style in
                            Text(style.displayName).tag(style)
                        }
                    }

                    Picker("Maximum Glow Time", selection: $settings.globalMaxGlowMinutes) {
                        Text("1 min").tag(1)
                        Text("2 min").tag(2)
                        Text("3 min").tag(3)
                        Text("5 min").tag(5)
                        Text("10 min").tag(10)
                        Text("15 min").tag(15)
                        Text("30 min").tag(30)
                    }
                }
            }

            Section("Display") {
                VStack(alignment: .leading, spacing: 4) {
                    Picker("Display Mode", selection: $settings.displaySupportMode) {
                        ForEach(DisplaySupportMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }

                    Text(settings.displaySupportMode.descriptionText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Interaction") {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Open Mode")
                        Spacer()
                        PreferencesSegmentedControl(
                            options: Array(NotchOpenTrigger.allCases),
                            selection: settings.openTrigger,
                            title: \.displayName
                        ) { settings.openTrigger = $0 }
                    }

                    Text(settings.openTrigger.descriptionText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                HStack {
                    Text("Hover Delay")
                        .frame(width: 140, alignment: .leading)
                    Slider(value: $settings.hoverDelay, in: 0.10...0.60, step: 0.05)
                    Text(String(format: "%.2fs", settings.hoverDelay))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Close Mode")
                        Spacer()
                        PreferencesSegmentedControl(
                            options: Array(NotchCloseTrigger.allCases),
                            selection: settings.closeTrigger,
                            title: \.displayName
                        ) { settings.closeTrigger = $0 }
                    }

                    Text(settings.closeTrigger.descriptionText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Toggle("Swipe Down Gesture", isOn: $settings.swipeGestures)
                        .pointerOnHover()
                    Text("Swipe down inside the expanded notch to collapse it.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Toggle("Auto-Hide in Fullscreen", isOn: $settings.autoHideFullscreen)
                    .pointerOnHover()
            }

            Section("Animation") {
                Picker("Open Animation", selection: $settings.notchAnimationStyle) {
                    ForEach(NotchAnimationStyle.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }

                HStack {
                    Text("Duration / Response")
                        .frame(width: 140, alignment: .leading)
                    Slider(value: $settings.notchAnimationDuration, in: 0.15...0.60, step: 0.05)
                    Text(String(format: "%.2fs", settings.notchAnimationDuration))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }
            }
            if permissions.isLoginItemEnabled {
                Section {
                    PermissionCardView(kind: .loginItems, embeddedInForm: true)
                }
            }
        }
        .formStyle(.grouped)
        .padding(.horizontal, 6)
        .onAppear {
            permissions.refresh()
        }
    }
}

private struct NotchStyleThumbnailCard: View {
    let style: NotchShapeTheme
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered = false
    @Environment(\.colorScheme) private var colorScheme

    private let macOSPrimaryBlue = Color(red: 0.039, green: 0.518, blue: 1.0)

    private var previewShape: NotchShape {
        switch style {
        case .obsidianCapsule:
            return NotchShape(topCornerRadius: 7, bottomCornerRadius: 7, concaveTopEarRadius: 0)
        case .stealthMicro:
            return NotchShape(topCornerRadius: 0, bottomCornerRadius: 7, concaveTopEarRadius: 4)
        case .cupertinoClassic:
            return NotchShape(topCornerRadius: 0, bottomCornerRadius: 8, concaveTopEarRadius: 9)
        }
    }

    private var previewTopPadding: CGFloat {
        style == .obsidianCapsule ? 5 : 0
    }

    private var previewWidth: CGFloat {
        switch style {
        case .obsidianCapsule:
            return 64
        case .stealthMicro:
            return 72
        case .cupertinoClassic:
            return 82
        }
    }

    private var shortTitle: String {
        switch style {
        case .obsidianCapsule:
            return "Capsule"
        case .stealthMicro:
            return "Micro"
        case .cupertinoClassic:
            return "Classic"
        }
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                // Mini macOS display top bezel preview
                ZStack(alignment: .top) {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: colorScheme == .dark
                                    ? [Color(white: 0.24), Color(white: 0.14)]
                                    : [Color(red: 0.88, green: 0.91, blue: 0.96), Color(red: 0.78, green: 0.83, blue: 0.91)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                    previewShape
                        .fill(Color.black)
                        .frame(width: previewWidth, height: 22)
                        .overlay(alignment: .center) {
                            // Subtle mini camera lens dot
                            Circle()
                                .fill(Color.white.opacity(0.18))
                                .frame(width: 4, height: 4)
                                .offset(y: -2)
                        }
                        .padding(.top, previewTopPadding)
                }
                .frame(height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(
                            isSelected ? macOSPrimaryBlue : Color.primary.opacity(isHovered ? 0.24 : 0.10),
                            lineWidth: isSelected ? 2 : 0.75
                        )
                )

                Text(shortTitle)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? macOSPrimaryBlue : .primary.opacity(0.82))
            }
            .padding(6)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isSelected ? macOSPrimaryBlue.opacity(colorScheme == .dark ? 0.14 : 0.08) : Color.primary.opacity(isHovered ? 0.04 : 0.02))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            guard hovering != isHovered else { return }
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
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
        .help(style.displayName)
    }
}
