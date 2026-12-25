import AppKit
import Foundation
import SwiftUI

enum PreferencesSection: String, CaseIterable, Identifiable {
    case general
    case modules
    case dropzone
    case clipboard
    case timers
    case prayerTimes
    case hydration
    case teleprompter
    case mirror
    case battery
    case caffeine
    case permissions
    case about

    static let moduleSections: [PreferencesSection] = [
        .dropzone, .clipboard, .timers, .prayerTimes, .hydration, .teleprompter, .mirror, .caffeine, .battery
    ]

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general:
            return "General"
        case .modules:
            return "Menu Order"
        case .dropzone:
            return "Dropzone"
        case .clipboard:
            return "Clipboard"
        case .timers:
            return "Timers"
        case .hydration:
            return "Hydration"
        case .mirror:
            return "Mirror"
        case .teleprompter:
            return "Teleprompter"
        case .prayerTimes:
            return "Prayer Times"
        case .battery:
            return "Battery"
        case .caffeine:
            return "Caffeine"
        case .permissions:
            return "Permissions"
        case .about:
            return "About"
        }
    }

    var systemImage: String {
        switch self {
        case .general:
            return "gearshape.fill"
        case .modules:
            return "list.bullet.indent"
        case .dropzone:
            return "tray.and.arrow.down.fill"
        case .clipboard:
            return "doc.on.clipboard.fill"
        case .timers:
            return "timer"
        case .hydration:
            return "drop.fill"
        case .mirror:
            return "camera.fill"
        case .teleprompter:
            return "text.alignleft"
        case .prayerTimes:
            return "moon.stars.fill"
        case .battery:
            return "battery.100percent"
        case .caffeine:
            return "cup.and.saucer.fill"
        case .permissions:
            return "lock.shield.fill"
        case .about:
            return "info.circle.fill"
        }
    }

    var subtitle: String {
        switch self {
        case .general:
            return "Startup, appearance, and interaction behavior"
        case .modules:
            return "Reorder and toggle modules shown in the notch bar"
        case .dropzone:
            return "Shelf file staging and AirDrop quick share"
        case .clipboard:
            return "Local clipboard history, filters, and retention limits"
        case .timers:
            return "Pomodoro cycles, custom countdown, and stopwatch"
        case .hydration:
            return "Daily water goal, schedule, and gentle reminders"
        case .mirror:
            return "On-demand camera preview and floating pop-out window"
        case .teleprompter:
            return "Script editor, auto-scroll speed, and floating window"
        case .prayerTimes:
            return "Offline astronomical prayer schedule and city picker"
        case .battery:
            return "Real-time battery monitor, metrics, and smart charge alerts"
        case .caffeine:
            return "Keep your Mac awake with native power assertions"
        case .permissions:
            return "Review and grant macOS permissions used by Hello Notch"
        case .about:
            return "Version info, updates, and feedback"
        }
    }

    var iconColor: Color {
        switch self {
        case .general:
            return .gray
        case .modules:
            return .teal
        case .dropzone:
            return .blue
        case .clipboard:
            return .purple
        case .timers:
            return .orange
        case .hydration:
            return .cyan
        case .mirror:
            return .pink
        case .teleprompter:
            return .indigo
        case .prayerTimes:
            return .green
        case .battery:
            return .yellow
        case .caffeine:
            return .orange
        case .permissions:
            return .blue
        case .about:
            return .secondary
        }
    }
}

struct PreferencesView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var clipboardStore: ClipboardStore
    @ObservedObject var teleprompterStore: TeleprompterStore
    @ObservedObject var prayerTimesStore: PrayerTimesStore
    @ObservedObject var updaterController: UpdaterController
    @State private var selectedSection: PreferencesSection = .general

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            detailPane
        }
        .frame(width: 720, height: 580)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            SidebarRowButton(
                section: .general,
                isSelected: selectedSection == .general,
                accentColor: settings.accentColor.color,
                isDisabledModule: false
            ) {
                select(.general)
            }
            .padding(.top, 12)

            SidebarRowButton(
                section: .modules,
                isSelected: selectedSection == .modules,
                accentColor: settings.accentColor.color,
                isDisabledModule: false
            ) {
                select(.modules)
            }

            Text("MODULES")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.top, 8)
                .padding(.bottom, 2)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(PreferencesSection.moduleSections) { section in
                        SidebarRowButton(
                            section: section,
                            isSelected: selectedSection == section,
                            accentColor: settings.accentColor.color,
                            isDisabledModule: isModuleDisabled(section)
                        ) {
                            select(section)
                        }
                    }
                }
            }

            Divider()
                .padding(.horizontal, 8)
                .padding(.vertical, 4)

            SidebarRowButton(
                section: .permissions,
                isSelected: selectedSection == .permissions,
                accentColor: settings.accentColor.color,
                isDisabledModule: false
            ) {
                select(.permissions)
            }

            SidebarRowButton(
                section: .about,
                isSelected: selectedSection == .about,
                accentColor: settings.accentColor.color,
                isDisabledModule: false
            ) {
                select(.about)
            }
            .padding(.bottom, 10)
        }
        .padding(.horizontal, 10)
        .frame(width: 204)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.65))
    }

    private var detailPane: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: selectedSection.systemImage)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(selectedSection.iconColor)
                    )

                VStack(alignment: .leading, spacing: 1) {
                    Text(selectedSection.title)
                        .font(.system(size: 17, weight: .semibold))
                    Text(selectedSection.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 12)

            Divider()

            Group {
                switch selectedSection {
                case .general:
                    GeneralPreferencesView(settings: settings)
                case .modules:
                    ModulesOrderPreferencesView(settings: settings)
                case .dropzone:
                    DropzoneModulePreferencesView(settings: settings)
                case .clipboard:
                    ClipboardModulePreferencesView(settings: settings, clipboardStore: clipboardStore)
                case .timers:
                    TimersModulePreferencesView(settings: settings)
                case .hydration:
                    HydrationModulePreferencesView(settings: settings)
                case .mirror:
                    MirrorModulePreferencesView(settings: settings)
                case .teleprompter:
                    TeleprompterModulePreferencesView(settings: settings, store: teleprompterStore)
                case .prayerTimes:
                    PrayerTimesModulePreferencesView(settings: settings, store: prayerTimesStore)
                case .battery:
                    BatteryModulePreferencesView(settings: settings)
                case .caffeine:
                    CaffeineModulePreferencesView(settings: settings)
                case .permissions:
                    PermissionsPreferencesView()
                case .about:
                    AboutPreferencesView(updaterController: updaterController)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.35))
    }

    private func select(_ section: PreferencesSection) {
        withAnimation(.easeInOut(duration: 0.14)) {
            selectedSection = section
        }
    }

    private func isModuleDisabled(_ section: PreferencesSection) -> Bool {
        switch section {
        case .dropzone:
            return !settings.enableShelf && !settings.enableAirDrop
        case .clipboard:
            return !settings.enableClipboard
        case .timers:
            return !settings.enableTimers
        case .hydration:
            return !settings.enableHydration
        case .mirror:
            return !settings.enableMirror
        case .teleprompter:
            return !settings.enableTeleprompter
        case .prayerTimes:
            return !settings.enablePrayerTimes
        case .battery:
            return !settings.enableBattery
        case .caffeine:
            return !settings.enableCaffeine
        default:
            return false
        }
    }
}

private struct SidebarRowButton: View {
    let section: PreferencesSection
    let isSelected: Bool
    let accentColor: Color
    let isDisabledModule: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: section.systemImage)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isSelected ? Color.white.opacity(0.24) : section.iconColor.opacity(isDisabledModule ? 0.35 : 0.9))
                    )

                Text(section.title)
                    .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? .white : (isDisabledModule ? .secondary : .primary))

                Spacer()

                if isDisabledModule {
                    Text("Off")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(isSelected ? .white.opacity(0.85) : .secondary)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isSelected ? accentColor : (isHovered ? Color.primary.opacity(0.08) : Color.clear))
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
        .help(section.subtitle)
    }
}

enum AppIconHelper {
    static var image: NSImage {
        if let named = NSImage(named: "AppIcon") {
            return named
        }
        return NSApp.applicationIconImage
    }
}
