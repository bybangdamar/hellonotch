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

                Picker("Default Tab", selection: $settings.defaultModule) {
                    ForEach(NotchModule.allCases) { module in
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
                Picker("Skin Mode", selection: Binding(
                    get: { settings.skinMode },
                    set: { newValue in
                        guard newValue != settings.skinMode else { return }
                        DispatchQueue.main.async { settings.skinMode = newValue }
                    }
                )) {
                    ForEach(SkinMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                Picker("Notch Size", selection: Binding(
                    get: { settings.notchSize },
                    set: { newValue in
                        guard newValue != settings.notchSize else { return }
                        DispatchQueue.main.async { settings.notchSize = newValue }
                    }
                )) {
                    ForEach(NotchSizePreset.allCases) { preset in
                        Text(preset.displayName).tag(preset)
                    }
                }
                .pickerStyle(.segmented)

                Picker("Accent Color", selection: $settings.accentColor) {
                    ForEach(AccentColorPreset.allCases) { preset in
                        Text(preset.displayName).tag(preset)
                    }
                }

                Toggle("Show Border", isOn: $settings.showNotchBorder)
                    .pointerOnHover()
                Toggle("Show Shadow Glow", isOn: $settings.showNotchShadowGlow)
                    .pointerOnHover()
            }

            Section("Behavior") {
                Picker("Open Animation", selection: $settings.notchAnimationStyle) {
                    ForEach(NotchAnimationStyle.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }

                HStack {
                    Text("Duration / Response")
                        .frame(width: 140, alignment: .leading)
                    Slider(value: $settings.notchAnimationDuration, in: 0.10...0.60, step: 0.05)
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
                Toggle("Cursor Outside to Close", isOn: $settings.hoverOutsideToClose)
                    .pointerOnHover()
                Toggle("Click Outside to Close", isOn: $settings.clickOutsideToClose)
                    .pointerOnHover()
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
            loginErrorMessage = "Approval is required in System Settings to run NotchZone at login."
            showOpenLoginSettingsButton = true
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
                loginErrorMessage = "Approval is required in System Settings to run NotchZone at login."
                showOpenLoginSettingsButton = true
            }
        } catch {
            launchAtLogin = SMAppService.mainApp.status == .enabled
            loginErrorMessage = "Could not update Launch at Login. Move NotchZone to Applications and allow it in Login Items."
            showOpenLoginSettingsButton = true
        }
    }
}
