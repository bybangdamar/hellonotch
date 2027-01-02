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
    case music
    case permissions
    case license
    case about

    static let moduleSections: [PreferencesSection] = [
        .dropzone, .clipboard, .timers, .prayerTimes, .hydration, .music, .teleprompter, .mirror, .caffeine, .battery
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
        case .music:
            return "Music"
        case .permissions:
            return "Permissions"
        case .license:
            return "License"
        case .about:
            return "About"
        }
    }

    var sidebarSystemImage: String {
        switch self {
        case .general:
            return "gearshape"
        case .modules:
            return "arrow.left.arrow.right"
        case .dropzone:
            return "square.and.arrow.down"
        case .clipboard:
            return "doc.on.doc"
        case .timers:
            return "timer"
        case .hydration:
            return "drop"
        case .mirror:
            return "camera"
        case .teleprompter:
            return "list.bullet"
        case .prayerTimes:
            return "moon.stars"
        case .battery:
            return "battery.100percent.bolt"
        case .caffeine:
            return "cup.and.saucer"
        case .music:
            return "music.note"
        case .permissions:
            return "shield"
        case .license:
            return "doc.text"
        case .about:
            return "info.circle"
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
            return "battery.100percent.bolt"
        case .caffeine:
            return "cup.and.saucer.fill"
        case .music:
            return "music.note"
        case .permissions:
            return "lock.shield.fill"
        case .license:
            return "doc.text.fill"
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
            return "Focus cycles, custom countdown, and stopwatch"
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
        case .music:
            return "Now playing indicator, playback controls, and artwork accent"
        case .permissions:
            return "Review and grant macOS permissions used by Hello Notch"
        case .license:
            return "Open-source licenses and third-party software notices"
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
        case .music:
            return .purple
        case .permissions:
            return .blue
        case .license:
            return .secondary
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
    @ObservedObject var musicStore: MusicStore
    @ObservedObject var updaterController: UpdaterController
    @State private var selectedSection: PreferencesSection = .general
    @Namespace private var sidebarNamespace

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            detailPane
        }
        .frame(width: 720, height: 580)
    }

    private func sidebarSectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 10.5, weight: .bold))
            .tracking(0.8)
            .foregroundStyle(.secondary.opacity(0.85))
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 4)
    }

    private var sidebar: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                sidebarSectionHeader("CORE")
                    .padding(.top, 6)

                SidebarRowButton(
                    section: .general,
                    isSelected: selectedSection == .general,
                    isDisabledModule: false,
                    namespace: sidebarNamespace
                ) {
                    select(.general)
                }

                SidebarRowButton(
                    section: .modules,
                    isSelected: selectedSection == .modules,
                    isDisabledModule: false,
                    namespace: sidebarNamespace
                ) {
                    select(.modules)
                }

                sidebarSectionHeader("MODULES")

                ForEach(PreferencesSection.moduleSections) { section in
                    SidebarRowButton(
                        section: section,
                        isSelected: selectedSection == section,
                        isDisabledModule: isModuleDisabled(section),
                        namespace: sidebarNamespace
                    ) {
                        select(section)
                    }
                }

                sidebarSectionHeader("SYSTEM")

                SidebarRowButton(
                    section: .permissions,
                    isSelected: selectedSection == .permissions,
                    isDisabledModule: false,
                    namespace: sidebarNamespace
                ) {
                    select(.permissions)
                }

                SidebarRowButton(
                    section: .about,
                    isSelected: selectedSection == .about,
                    isDisabledModule: false,
                    showBadgeDot: updaterController.hasAvailableUpdate,
                    namespace: sidebarNamespace
                ) {
                    select(.about)
                }
            }
            .padding(.bottom, 12)
        }
        .frame(width: 204)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.72))
    }

    private var detailPane: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(selectedSection.title)
                    .font(.system(size: 17, weight: .semibold))
                Text(selectedSection.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
                case .music:
                    MusicModulePreferencesView(settings: settings, store: musicStore)
                case .permissions:
                    PermissionsPreferencesView()
                case .license:
                    LicensePreferencesView(settings: settings)
                case .about:
                    AboutPreferencesView(settings: settings, updaterController: updaterController)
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
        case .music:
            return !settings.musicModuleEnabled
        default:
            return false
        }
    }
}

private struct SidebarRowButton: View {
    let section: PreferencesSection
    let isSelected: Bool
    let isDisabledModule: Bool
    var showBadgeDot: Bool = false
    let namespace: Namespace.ID
    let action: () -> Void

    @State private var isHovered = false
    @Environment(\.colorScheme) private var colorScheme

    private var macOSPrimaryBlue: Color {
        Color(red: 0.039, green: 0.518, blue: 1.0)
    }

    private var activeTint: Color {
        colorScheme == .dark
            ? Color(red: 0.23, green: 0.62, blue: 1.0)
            : Color(red: 0.0, green: 0.42, blue: 0.85)
    }

    private var rowBackground: Color {
        if isSelected {
            return macOSPrimaryBlue.opacity(colorScheme == .dark ? 0.18 : 0.12)
        }
        if isHovered {
            return Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.05)
        }
        return .clear
    }

    private var foregroundColor: Color {
        if isSelected {
            return activeTint
        }
        if isHovered {
            return .primary
        }
        return .primary.opacity(0.76)
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: section.sidebarSystemImage)
                    .font(.system(size: 13.5, weight: isSelected ? .semibold : .regular))
                    .frame(width: 18, height: 18, alignment: .center)

                Text(section.title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)

                Spacer()

                if isDisabledModule {
                    Text("Off")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(isSelected ? activeTint.opacity(0.85) : .secondary.opacity(0.75))
                } else if showBadgeDot {
                    Circle()
                        .fill(macOSPrimaryBlue)
                        .frame(width: 6, height: 6)
                }
            }
            .foregroundStyle(foregroundColor)
            .padding(.leading, 18)
            .padding(.trailing, 14)
            .padding(.vertical, 7.5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(rowBackground)
            .overlay(alignment: .leading) {
                if isSelected {
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(macOSPrimaryBlue)
                        .frame(width: 3)
                        .matchedGeometryEffect(id: "sidebarAccentBar", in: namespace)
                }
            }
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
