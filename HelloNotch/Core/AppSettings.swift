import AppKit
import Combine
import Foundation
import SwiftUI

final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    static let clipboardLimitPresets: [Int] = [10, 20, 30, 40, 50]
    static let musicLyricsCacheLimitPresets: [Int] = [50, 100, 200, 500]

    // MARK: - General / Startup
    @AppStorage("defaultModule") var defaultModule: NotchModule = .shelf
    @AppStorage("showMenuBarIcon") var showMenuBarIcon: Bool = true

    // MARK: - Appearance
    @AppStorage("skinMode") var skinMode: SkinMode = .dark
    @AppStorage("liquidGlassEnabled") var liquidGlassEnabled: Bool = false
    @AppStorage("glassEffectMode") var glassEffectMode: GlassEffectMode = .frosted
    /// 5-step glass tint intensity (20%, 40%, 60%, 80%, 100%) applied when Glass Effect is enabled.
    @AppStorage("liquidGlassTintLevel") var liquidGlassTintLevel: Int = 2
    @Published private(set) var systemIsDarkAppearance: Bool = true

    /// Resolves whether the expanded/peeking notch surface should render dark ink or light ink.
    var isDarkSurface: Bool {
        switch skinMode {
        case .dark:
            return true
        case .light:
            return false
        case .auto:
            return systemIsDarkAppearance
        }
    }
    @AppStorage("notchShapeTheme") var notchShapeTheme: NotchShapeTheme = .cupertinoClassic
    @AppStorage("notchHeightLevel") var notchHeightLevel: Int = 5

    /// Base expanded notch size (width auto-expands dynamically to fit enabled modules).
    static let defaultExpandedSize = CGSize(width: 560, height: 226)

    /// Vertical height adjustment applied to minimize and preview menu (-4, -3, -2, -1, 0 pt).
    var notchHeightOffset: CGFloat {
        CGFloat(min(5, max(1, notchHeightLevel)) - 5)
    }
    @AppStorage("accentColor") var accentColor: AccentColorPreset = .system
    @AppStorage("showNotchBorder") var showNotchBorder: Bool = true
    @AppStorage("showNotchShadow") var showNotchShadow: Bool = true
    @AppStorage("showNotchShadowGlow") var showNotchShadowGlow: Bool = true
    @AppStorage("globalMaxGlowMinutes") var globalMaxGlowMinutes: Int = 5
    @AppStorage("glowAnimationStyle") var glowAnimationStyle: GlowAnimationStyle = .shimmer

    // MARK: - Behavior
    @AppStorage("displaySupportMode") var displaySupportMode: DisplaySupportMode = .primaryDisplayOnly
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
    @AppStorage("musicModuleEnabled") var musicModuleEnabled: Bool = true

    // MARK: - Module Order
    @AppStorage("moduleOrderRaw") var moduleOrderRaw: String = NotchModule.defaultOrder.map(\.rawValue).joined(separator: ",")
    @AppStorage("hiddenBarModulesRaw") var hiddenBarModulesRaw: String = ""
    @AppStorage("leftMenuCount") var leftMenuCount: Int = 5

    // MARK: - Shelf (always enabled)
    @AppStorage("shelfDefaultMode") var shelfDefaultMode: ShelfTransferMode = .copy
    @AppStorage("shelfShowFileCountBadge") var shelfShowFileCountBadge: Bool = true
    @AppStorage("shelfAutoResetModeWhenEmpty") var shelfAutoResetModeWhenEmpty: Bool = true
    @AppStorage("shelfAutoCleanPolicy") var shelfAutoCleanPolicy: AutoCleanPolicy = .never

    // MARK: - AirDrop
    @AppStorage("airDropAllowFolders") var airDropAllowFolders: Bool = true

    // MARK: - Scan to Send (Local Receive)
    static let receiveAutoStopPresets: [Int] = [10, 15, 30]
    @AppStorage("receiveAutoStopMinutes") var receiveAutoStopMinutes: Int = 15
    @AppStorage("receiveNotificationAlert") var receiveNotificationAlert: Bool = true
    @AppStorage("receiveNotificationSound") var receiveNotificationSound: Bool = true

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
    @AppStorage("timersPomodoroGlowColor") var timersPomodoroGlowColor: GlowColorPreset = .blue
    @AppStorage("timersCountdownGlowColor") var timersCountdownGlowColor: GlowColorPreset = .blue
    @AppStorage("timersStopwatchGlowColor") var timersStopwatchGlowColor: GlowColorPreset = .blue
    @AppStorage("timersShowCollapsedCountdown") var timersShowCollapsedCountdown: Bool = true

    // MARK: - Work Mode & Eye Rest (20-20-20)
    @AppStorage("workModeEnabled") var workModeEnabled: Bool = false
    @AppStorage("workModeStartHour") var workModeStartHour: Int = 8
    @AppStorage("workModeEndHour") var workModeEndHour: Int = 17
    @AppStorage("workModeActiveDaysRaw") var workModeActiveDaysRaw: String = "2,3,4,5,6"
    @AppStorage("workModeLunchBreakEnabled") var workModeLunchBreakEnabled: Bool = false
    @AppStorage("workModeLunchBreakStartHour") var workModeLunchBreakStartHour: Int = 12
    @AppStorage("workModeLunchBreakEndHour") var workModeLunchBreakEndHour: Int = 13
    @AppStorage("workModeLunchBreakStartMinutes") var workModeLunchBreakStartMinutes: Int = 720
    @AppStorage("workModeLunchBreakEndMinutes") var workModeLunchBreakEndMinutes: Int = 780
    @AppStorage("eyeRestEnabled") var eyeRestEnabled: Bool = false
    @AppStorage("eyeRestIntervalMinutes") var eyeRestIntervalMinutes: Int = 20
    @AppStorage("eyeRestDurationSeconds") var eyeRestDurationSeconds: Int = 20
    @AppStorage("eyeRestAlertEnabled") var eyeRestAlertEnabled: Bool = true
    @AppStorage("eyeRestSoundEnabled") var eyeRestSoundEnabled: Bool = false
    @AppStorage("eyeRestGlowColor") var eyeRestGlowColor: GlowColorPreset = .tosca

    var workModeActiveDays: Set<Int> {
        get {
            let parsed = workModeActiveDaysRaw
                .split(separator: ",")
                .compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
                .filter { (1...7).contains($0) }
            return Set(parsed)
        }
        set {
            let valid = newValue.filter { (1...7).contains($0) }.sorted()
            workModeActiveDaysRaw = valid.map(String.init).joined(separator: ",")
        }
    }

    // MARK: - Battery
    @AppStorage("batteryNotificationAlert") var batteryNotificationAlert: Bool = true
    @AppStorage("batteryNotificationSound") var batteryNotificationSound: Bool = true
    @AppStorage("batteryShowNotchGlow") var batteryShowNotchGlow: Bool = true
    @AppStorage("batteryLowGlowColor") var batteryLowGlowColor: GlowColorPreset = .red
    @AppStorage("batteryFullGlowColor") var batteryFullGlowColor: GlowColorPreset = .green
    @AppStorage("batteryShowCollapsedIndicator") var batteryShowCollapsedIndicator: Bool = true
    @AppStorage("batteryShowDetailedMetrics") var batteryShowDetailedMetrics: Bool = true
    @AppStorage("batteryLowAlertEnabled") var batteryLowAlertEnabled: Bool = true
    @AppStorage("batteryLowAlertThreshold") var batteryLowAlertThreshold: Int = 20
    @AppStorage("batteryFullAlertEnabled") var batteryFullAlertEnabled: Bool = true
    @AppStorage("batteryFullAlertThreshold") var batteryFullAlertThreshold: Int = 80

    // MARK: - Caffeine
    @AppStorage("caffeineShowCollapsedIndicator") var caffeineShowCollapsedIndicator: Bool = true
    @AppStorage("caffeineDefaultDuration") var caffeineDefaultDuration: CaffeineDuration = .m30
    @AppStorage("caffeineNotificationAlert") var caffeineNotificationAlert: Bool = true
    @AppStorage("caffeineNotificationSound") var caffeineNotificationSound: Bool = true
    @AppStorage("caffeineShowNotchGlow") var caffeineShowNotchGlow: Bool = true
    @AppStorage("caffeineGlowColor") var caffeineGlowColor: GlowColorPreset = .orange
    @AppStorage("caffeineAutoDisableOnLowBattery") var caffeineAutoDisableOnLowBattery: Bool = true

    // MARK: - Music
    @AppStorage("musicShowInNotchBar") var musicShowInNotchBar: Bool = true
    @AppStorage("musicShowInCollapsedNotch") var musicShowInCollapsedNotch: Bool = true
    @AppStorage("musicAutoHideWhenPaused") var musicAutoHideWhenPaused: Bool = true
    @AppStorage("musicUseAlbumAccent") var musicUseAlbumAccent: Bool = true
    @AppStorage("musicHDArtworkEnabled") var musicHDArtworkEnabled: Bool = false
    @AppStorage("musicGlowColor") var musicGlowColor: GlowColorPreset = .purple
    @AppStorage("musicLyricsEnabled") var musicLyricsEnabled: Bool = false
    @AppStorage("musicShowInlineLyrics") var musicShowInlineLyrics: Bool = true
    @AppStorage("musicFullscreenShowLyrics") var musicFullscreenShowLyrics: Bool = true
    @AppStorage("musicLyricsFontSize") var musicLyricsFontSize: Double = 34.0
    @AppStorage("musicLyricsCacheLimit") var musicLyricsCacheLimit: Int = 100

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
    @AppStorage("hydrationGlowColor") var hydrationGlowColor: GlowColorPreset = .cyan

    // MARK: - Teleprompter
    @AppStorage("teleprompterDefaultSpeed") var teleprompterDefaultSpeed: Double = 6.0
    @AppStorage("teleprompterDefaultFontSize") var teleprompterDefaultFontSize: Double = 16.0
    @AppStorage("teleprompterPopOutAlwaysOnTop") var teleprompterPopOutAlwaysOnTop: Bool = true

    // MARK: - Prayer Times
    @AppStorage("prayerCityID") var prayerCityID: String = PrayerCity.defaultCity.id
    @AppStorage("prayerCityName") var prayerCityName: String = PrayerCity.defaultCity.name
    @AppStorage("prayerCityCountry") var prayerCityCountry: String = PrayerCity.defaultCity.country
    @AppStorage("prayerCityLatitude") var prayerCityLatitude: Double = PrayerCity.defaultCity.latitude
    @AppStorage("prayerCityLongitude") var prayerCityLongitude: Double = PrayerCity.defaultCity.longitude
    @AppStorage("prayerCityTimeZoneID") var prayerCityTimeZoneID: String = PrayerCity.defaultCity.timeZoneIdentifier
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
    @AppStorage("prayerGlowColor") var prayerGlowColor: GlowColorPreset = .green

    // MARK: - Updates
    @AppStorage("automaticallyChecksForUpdates") var automaticallyChecksForUpdates: Bool = true
    @AppStorage("skippedUpdateVersion") var skippedUpdateVersion: String = ""
    @AppStorage("dismissedMiniNotchVersion") var dismissedMiniNotchVersion: String = ""
    @AppStorage("showUpdateBannerInMiniNotch") var showUpdateBannerInMiniNotch: Bool = true
    @AppStorage("updateGlowColor") var updateGlowColor: GlowColorPreset = .light
    @AppStorage("lastSuccessfulUpdateCheckTimestamp") var lastSuccessfulUpdateCheckTimestamp: Double = 0

    var lastSuccessfulUpdateCheckDate: Date? {
        get {
            lastSuccessfulUpdateCheckTimestamp > 0
                ? Date(timeIntervalSince1970: lastSuccessfulUpdateCheckTimestamp)
                : nil
        }
        set {
            lastSuccessfulUpdateCheckTimestamp = newValue?.timeIntervalSince1970 ?? 0
        }
    }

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

    var hiddenBarModules: Set<NotchModule> {
        let ids = hiddenBarModulesRaw
            .split(separator: ",")
            .map { String($0).trimmingCharacters(in: .whitespaces) }
        return Set(ids.compactMap { NotchModule(rawValue: $0) })
    }

    func isShownInNotchBar(_ module: NotchModule) -> Bool {
        !hiddenBarModules.contains(module)
    }

    func setShownInNotchBar(_ module: NotchModule, _ shown: Bool) {
        var current = hiddenBarModules
        if shown {
            current.remove(module)
        } else {
            // Ensure at least one enabled module stays visible in the notch bar.
            let remainingVisible = enabledModules.filter { $0 != module && !current.contains($0) }
            guard !remainingVisible.isEmpty else {
                if module == .music {
                    musicShowInNotchBar = true
                }
                return
            }
            current.insert(module)
        }
        hiddenBarModulesRaw = current.map(\.rawValue).sorted().joined(separator: ",")
        if module == .music {
            musicShowInNotchBar = !current.contains(.music)
        }
    }

    var visibleBarModules: [NotchModule] {
        let visible = enabledModules.filter { isShownInNotchBar($0) }
        return visible.isEmpty ? enabledModules : visible
    }

    /// Count of visible modules belonging to the left side, preventing right-side modules from being pulled across the notch when a left-side module is hidden.
    var visibleLeftCount: Int {
        let leftAssigned = leftSideModules(from: orderedModules)
        let visibleLeft = leftAssigned.filter { isEnabled($0) && isShownInNotchBar($0) }
        return visibleLeft.count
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
        case .music:
            return musicModuleEnabled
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
        case .music:
            musicModuleEnabled = enabled
        }
    }

    private var appearanceObserver: NSObjectProtocol?

    private init() {
        // Migrate legacy SkinMode values ("darkSolid" / "adaptiveGlass") cleanly.
        let defaults = UserDefaults.standard
        if let rawSkin = defaults.string(forKey: "skinMode") {
            if rawSkin == "adaptiveGlass" {
                defaults.set(SkinMode.dark.rawValue, forKey: "skinMode")
                defaults.set(true, forKey: "liquidGlassEnabled")
            } else if rawSkin == "darkSolid" {
                defaults.set(SkinMode.dark.rawValue, forKey: "skinMode")
            }
        }

        // Keep `musicShowInNotchBar` in sync with `hiddenBarModulesRaw`.
        let initialHidden = hiddenBarModules
        if !musicShowInNotchBar && !initialHidden.contains(.music) {
            var updated = initialHidden
            updated.insert(.music)
            hiddenBarModulesRaw = updated.map(\.rawValue).sorted().joined(separator: ",")
        } else if initialHidden.contains(.music) && musicShowInNotchBar {
            musicShowInNotchBar = false
        }

        systemIsDarkAppearance = Self.detectSystemIsDark()
        appearanceObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.systemIsDarkAppearance = Self.detectSystemIsDark()
            }
        }
    }

    private static func detectSystemIsDark() -> Bool {
        let style = UserDefaults.standard.string(forKey: "AppleInterfaceStyle")
        return style == "Dark"
    }
}
