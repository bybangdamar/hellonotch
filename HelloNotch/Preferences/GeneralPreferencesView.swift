import Foundation
import ServiceManagement
import SwiftUI

struct GeneralPreferencesView: View {
    @ObservedObject var settings: AppSettings
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginErrorMessage: String?
    @State private var showOpenLoginSettingsButton = false

    var body: some View {
        Form {
            Section("Startup") {
                Toggle("Launch at Login", isOn: Binding(
                    get: { launchAtLogin },
                    set: { setLaunchAtLogin($0) }
                ))
                .pointerOnHover()

                if let loginErrorMessage {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(loginErrorMessage)
                            .font(.caption)
                            .foregroundStyle(.red)

                        if showOpenLoginSettingsButton {
                            Button {
                                SMAppService.openSystemSettingsLoginItems()
                            } label: {
                                Label("Open Login Items Settings", systemImage: "arrow.up.forward.square")
                                    .font(.system(size: 11, weight: .semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                            }
                            .buttonStyle(HoverCapsuleButtonStyle(
                                normalBackground: Color.accentColor.opacity(0.16),
                                hoverBackground: Color.accentColor,
                                normalForeground: Color.accentColor,
                                hoverForeground: .white
                            ))
                            .help("Open System Settings → General → Login Items & Extensions")
                        }
                    }
                    .padding(.vertical, 2)
                }

                Picker("Default Tab", selection: Binding(
                    get: {
                        settings.enabledModules.contains(settings.defaultModule)
                            ? settings.defaultModule
                            : (settings.enabledModules.first ?? .shelf)
                    },
                    set: { newValue in
                        settings.defaultModule = newValue
                    }
                )) {
                    ForEach(settings.enabledModules) { module in
                        Text(module.title).tag(module)
                    }
                }

                Toggle("Show in Menu Bar", isOn: $settings.showMenuBarIcon)
                    .pointerOnHover()
                    .onChange(of: settings.showMenuBarIcon) { _, _ in
                        NotificationCenter.default.post(name: .notchZoneMenuBarVisibilityChanged, object: nil)
                    }
            }

            Section("Appearance") {
                HStack {
                    Text("Skin Mode")
                    Spacer()
                    PreferencesSegmentedControl(
                        options: Array(SkinMode.allCases),
                        selection: settings.skinMode,
                        title: \.displayName
                    ) { settings.skinMode = $0 }
                }

                HStack {
                    Text("Notch Size")
                    Spacer()
                    PreferencesSegmentedControl(
                        options: Array(NotchSizePreset.allCases),
                        selection: settings.notchSize,
                        title: \.displayName
                    ) { settings.notchSize = $0 }
                }

                Picker("Accent Color", selection: $settings.accentColor) {
                    ForEach(AccentColorPreset.allCases) { preset in
                        Text(preset.displayName).tag(preset)
                    }
                }

                Toggle("Show Border", isOn: $settings.showNotchBorder)
                    .pointerOnHover()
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

            Section("Behavior") {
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

                HStack {
                    Text("Hover Delay")
                        .frame(width: 140, alignment: .leading)
                    Slider(value: $settings.hoverDelay, in: 0.10...0.60, step: 0.05)
                    Text(String(format: "%.2fs", settings.hoverDelay))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }

                Toggle("Auto-Hide in Fullscreen", isOn: $settings.autoHideFullscreen)
                    .pointerOnHover()
                VStack(alignment: .leading, spacing: 2) {
                    Toggle("Swipe Down Gesture", isOn: $settings.swipeGestures)
                        .pointerOnHover()
                    Text("Swipe down inside the expanded notch to collapse it.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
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
            }
        }
        .formStyle(.grouped)
        .padding(.horizontal, 6)
        .onAppear {
            refreshLaunchAtLoginStatus()
        }
    }

    private func refreshLaunchAtLoginStatus() {
        let status = SMAppService.mainApp.status
        launchAtLogin = status == .enabled
        if status == .requiresApproval {
            loginErrorMessage = "Approval is required in System Settings to run Hello Notch at login."
            showOpenLoginSettingsButton = true
        } else {
            loginErrorMessage = nil
            showOpenLoginSettingsButton = false
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        loginErrorMessage = nil
        showOpenLoginSettingsButton = false
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            let status = SMAppService.mainApp.status
            launchAtLogin = status == .enabled
            if status == .requiresApproval {
                loginErrorMessage = "Approval is required in System Settings to run Hello Notch at login."
                showOpenLoginSettingsButton = true
            }
        } catch {
            launchAtLogin = SMAppService.mainApp.status == .enabled
            loginErrorMessage = "Could not update Launch at Login. Move Hello Notch to Applications and allow it in Login Items."
            showOpenLoginSettingsButton = true
        }
    }
}
