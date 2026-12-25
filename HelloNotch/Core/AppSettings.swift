import Combine
import Foundation
import SwiftUI

final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    static let clipboardLimitPresets: [Int] = [10, 20, 30, 40, 50]

    // MARK: - General / Startup
    @AppStorage("defaultModule") var defaultModule: NotchModule = .shelf
    @AppStorage("showMenuBarIcon") var showMenuBarIcon: Bool = true

    // MARK: - Appearance
    @AppStorage("skinMode") var skinMode: SkinMode = .darkSolid
    @AppStorage("notchSize") var notchSize: NotchSizePreset = .compact
    @AppStorage("accentColor") var accentColor: AccentColorPreset = .system
    @AppStorage("showNotchBorder") var showNotchBorder: Bool = true
    @AppStorage("showNotchShadowGlow") var showNotchShadowGlow: Bool = true

    // MARK: - Behavior
    @AppStorage("openTrigger") var openTrigger: NotchOpenTrigger = .clickToExpand
    @AppStorage("closeTrigger") var closeTrigger: NotchCloseTrigger = .both
    @AppStorage("hoverDelay") var hoverDelay: Double = 0.2
    @AppStorage("notchAnimationStyle") var notchAnimationStyle: NotchAnimationStyle = .springBouncy
    @AppStorage("notchAnimationDuration") var notchAnimationDuration: Double = 0.34
    @AppStorage("autoHideFullscreen") var autoHideFullscreen: Bool = false
    @AppStorage("swipeGestures") var swipeGestures: Bool = false

    // MARK: - Module Toggles
    @AppStorage("enableShelf") var enableShelf: Bool = true
    @AppStorage("enableAirDrop") var enableAirDrop: Bool = true
    @AppStorage("enableClipboard") var enableClipboard: Bool = true
    @AppStorage("enableTimers") var enableTimers: Bool = true
    @AppStorage("enableMirror") var enableMirror: Bool = true
    @AppStorage("enableHydration") var enableHydration: Bool = true
    @AppStorage("enableTeleprompter") var enableTeleprompter: Bool = true
    @AppStorage("enablePrayerTimes") var enablePrayerTimes: Bool = true
    @AppStorage("enableBattery") var enableBattery: Bool = true
    @AppStorage("enableCaffeine") var enableCaffeine: Bool = true

    // MARK: - Module Order
    @AppStorage("moduleOrderRaw") var moduleOrderRaw: String = NotchModule.defaultOrder.map(\.rawValue).joined(separator: ",")
    @AppStorage("leftMenuCount") var leftMenuCount: Int = 5

    // MARK: - Shelf (always enabled)
    @AppStorage("shelfDefaultMode") var shelfDefaultMode: ShelfTransferMode = .copy
    @AppStorage("shelfShowFileCountBadge") var shelfShowFileCountBadge: Bool = true
    @AppStorage("shelfAutoResetModeWhenEmpty") var shelfAutoResetModeWhenEmpty: Bool = true
    @AppStorage("shelfAutoCleanPolicy") var shelfAutoCleanPolicy: AutoCleanPolicy = .never

    // MARK: - AirDrop
    @AppStorage("airDropAllowFolders") var airDropAllowFolders: Bool = true

    // MARK: - Clipboard
    @AppStorage("clipboardMaxLimit") var clipboardMaxLimit: Int = 30
    @AppStorage("clipboardViewMode") var clipboardViewMode: ClipboardViewMode = .list
    @AppStorage("clipboardOCREnabled") var clipboardOCREnabled: Bool = true
    @AppStorage("clipboardOCRSaveToHistory") var clipboardOCRSaveToHistory: Bool = true
    @AppStorage("clipboardAutoCleanPolicy") var clipboardAutoCleanPolicy: AutoCleanPolicy = .never

    // MARK: - Timers
    @AppStorage("timersDefaultMinutes") var timersDefaultMinutes: Int = 25
    @AppStorage("timersBreakMinutes") var timersBreakMinutes: Int = 5
    @AppStorage("timersNotificationAlert") var timersNotificationAlert: Bool = true
    @AppStorage("timersNotificationSound") var timersNotificationSound: Bool = true
    @AppStorage("timersShowNotchGlow") var timersShowNotchGlow: Bool = true
    @AppStorage("timersMaxGlowMinutes") var timersMaxGlowMinutes: Int = 5
    @AppStorage("timersPomodoroGlowColor") var timersPomodoroGlowColor: GlowColorPreset = .orange
    @AppStorage("timersCountdownGlowColor") var timersCountdownGlowColor: GlowColorPreset = .orange
    @AppStorage("timersStopwatchGlowColor") var timersStopwatchGlowColor: GlowColorPreset = .blue
    @AppStorage("timersShowCollapsedCountdown") var timersShowCollapsedCountdown: Bool = true

    // MARK: - Battery
    @AppStorage("batteryNotificationAlert") var batteryNotificationAlert: Bool = true
    @AppStorage("batteryNotificationSound") var batteryNotificationSound: Bool = true
    @AppStorage("batteryShowNotchGlow") var batteryShowNotchGlow: Bool = true
    @AppStorage("batteryMaxGlowMinutes") var batteryMaxGlowMinutes: Int = 5
    @AppStorage("batteryLowGlowColor") var batteryLowGlowColor: GlowColorPreset = .red
    @AppStorage("batteryFullGlowColor") var batteryFullGlowColor: GlowColorPreset = .green
    @AppStorage("batteryShowCollapsedIndicator") var batteryShowCollapsedIndicator: Bool = true
    @AppStorage("batteryShowDetailedMetrics") var batteryShowDetailedMetrics: Bool = true
    @AppStorage("batteryShowBluetoothDevices") var batteryShowBluetoothDevices: Bool = true
    @AppStorage("batteryLowAlertEnabled") var batteryLowAlertEnabled: Bool = true
    @AppStorage("batteryLowAlertThreshold") var batteryLowAlertThreshold: Int = 20
    @AppStorage("batteryFullAlertEnabled") var batteryFullAlertEnabled: Bool = true
    @AppStorage("batteryFullAlertThreshold") var batteryFullAlertThreshold: Int = 80

    // MARK: - Caffeine
    @AppStorage("caffeineShowCollapsedIndicator") var caffeineShowCollapsedIndicator: Bool = true
    @AppStorage("caffeineDefaultDuration") var caffeineDefaultDuration: CaffeineDuration = .h1
    @AppStorage("caffeineNotificationAlert") var caffeineNotificationAlert: Bool = true
    @AppStorage("caffeineNotificationSound") var caffeineNotificationSound: Bool = true
    @AppStorage("caffeineShowNotchGlow") var caffeineShowNotchGlow: Bool = true
    @AppStorage("caffeineMaxGlowMinutes") var caffeineMaxGlowMinutes: Int = 5
    @AppStorage("caffeineGlowColor") var caffeineGlowColor: GlowColorPreset = .orange
    @AppStorage("caffeineAutoDisableOnLowBattery") var caffeineAutoDisableOnLowBattery: Bool = true

    // MARK: - Mirror
    @AppStorage("mirrorHorizontalFlip") var mirrorHorizontalFlip: Bool = true
    @AppStorage("mirrorPopOutAlwaysOnTop") var mirrorPopOutAlwaysOnTop: Bool = true

    // MARK: - Hydration
    @AppStorage("hydrationDailyGoal") var hydrationDailyGoal: Int = 8
    @AppStorage("hydrationIntervalMinutes") var hydrationIntervalMinutes: Int = 60
    @AppStorage("hydrationStartHour") var hydrationStartHour: Int = 8
    @AppStorage("hydrationEndHour") var hydrationEndHour: Int = 18
    @AppStorage("hydrationNotificationAlert") var hydrationNotificationAlert: Bool = true
    @AppStorage("hydrationNotificationSound") var hydrationNotificationSound: Bool = true
    @AppStorage("hydrationShowNotchGlow") var hydrationShowNotchGlow: Bool = true
    @AppStorage("hydrationMaxGlowMinutes") var hydrationMaxGlowMinutes: Int = 5
    @AppStorage("hydrationGlowColor") var hydrationGlowColor: GlowColorPreset = .cyan

    // MARK: - Teleprompter
    @AppStorage("teleprompterDefaultSpeed") var teleprompterDefaultSpeed: Double = 6.0
    @AppStorage("teleprompterDefaultFontSize") var teleprompterDefaultFontSize: Double = 16.0
    @AppStorage("teleprompterPopOutAlwaysOnTop") var teleprompterPopOutAlwaysOnTop: Bool = true

    // MARK: - Prayer Times
    @AppStorage("prayerCityID") var prayerCityID: String = PrayerCity.defaultCity.id
    @AppStorage("prayerUseCustomCoordinates") var prayerUseCustomCoordinates: Bool = false
    @AppStorage("prayerCustomLatitude") var prayerCustomLatitude: Double = PrayerCity.defaultCity.latitude
    @AppStorage("prayerCustomLongitude") var prayerCustomLongitude: Double = PrayerCity.defaultCity.longitude
    @AppStorage("prayerCalculationMethod") var prayerCalculationMethod: PrayerCalculationMethod = .kemenagRI
    @AppStorage("prayerReminderOffsetMinutes") var prayerReminderOffsetMinutes: Int = 5
    @AppStorage("prayerNotificationAlert") var prayerNotificationAlert: Bool = true
    @AppStorage("prayerNotificationSound") var prayerNotificationSound: Bool = true
    @AppStorage("prayerShowCollapsedIndicator") var prayerShowCollapsedIndicator: Bool = true
    @AppStorage("prayerCollapsedLeadMinutes") var prayerCollapsedLeadMinutes: Int = 60
    @AppStorage("prayerCollapsedDisplayMode") var prayerCollapsedDisplayMode: PrayerCollapsedDisplayMode = .scheduledTime
    @AppStorage("prayerShowNotchGlow") var prayerShowNotchGlow: Bool = true
    @AppStorage("prayerMaxGlowMinutes") var prayerMaxGlowMinutes: Int = 5
    @AppStorage("prayerGlowColor") var prayerGlowColor: GlowColorPreset = .green

    var orderedModules: [NotchModule] {
        let savedIDs = moduleOrderRaw
            .split(separator: ",")
            .map { String($0).trimmingCharacters(in: .whitespaces) }
        var seen = Set<NotchModule>()
        var result: [NotchModule] = []
        for id in savedIDs {
            let normalized = (id == "focus") ? "timers" : id
            if let module = NotchModule(rawValue: normalized), !seen.contains(module) {
                seen.insert(module)
                result.append(module)
            }
        }
        for module in NotchModule.defaultOrder where !seen.contains(module) {
            result.append(module)
        }
        return result
    }

    func updateModuleOrder(_ modules: [NotchModule]) {
        moduleOrderRaw = modules.map(\.rawValue).joined(separator: ",")
    }

    func leftSideModules(from modules: [NotchModule]) -> [NotchModule] {
        let clamped = max(0, min(modules.count, leftMenuCount))
        return Array(modules.prefix(clamped))
    }

    func rightSideModules(from modules: [NotchModule]) -> [NotchModule] {
        let leftCount = leftSideModules(from: modules).count
        return Array(modules.dropFirst(leftCount))
    }

    var enabledModules: [NotchModule] {
        orderedModules.filter { isEnabled($0) }
    }

    func isEnabled(_ module: NotchModule) -> Bool {
        switch module {
        case .shelf:
            return true
        case .clipboard:
            return enableClipboard
        case .timers:
            return enableTimers
        case .mirror:
            return enableMirror
        case .hydration:
            return enableHydration
        case .teleprompter:
            return enableTeleprompter
        case .prayerTimes:
            return enablePrayerTimes
        case .battery:
            return enableBattery
        case .caffeine:
            return enableCaffeine
        }
    }

    func setEnabled(_ enabled: Bool, for module: NotchModule) {
        switch module {
        case .shelf:
            enableShelf = true
        case .clipboard:
            enableClipboard = enabled
        case .timers:
            enableTimers = enabled
        case .mirror:
            enableMirror = enabled
        case .hydration:
            enableHydration = enabled
        case .teleprompter:
            enableTeleprompter = enabled
        case .prayerTimes:
            enablePrayerTimes = enabled
        case .battery:
            enableBattery = enabled
        case .caffeine:
            enableCaffeine = enabled
        }
    }

    private init() {}
}
