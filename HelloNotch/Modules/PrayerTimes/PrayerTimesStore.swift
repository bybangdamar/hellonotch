import AppKit
import Combine
import Foundation
import UserNotifications

final class PrayerTimesStore: ObservableObject {
    @Published private(set) var todaySchedule: [PrayerEntry] = []
    @Published private(set) var nextPrayer: PrayerEntry?
    @Published private(set) var countdownText: String = "--"
    @Published private(set) var isReminderGlowActive: Bool = false
    @Published private(set) var activeReminderEntry: PrayerEntry?

    private let settings: AppSettings
    private var scheduleWorkItem: DispatchWorkItem?
    private var settingsCancellable: AnyCancellable?
    private var lastCalculatedDayKey: String = ""
    private var lastConfigSignature: String = ""
    private var cachedTomorrowDayKey: String = ""
    private var cachedTomorrowFajr: PrayerEntry?
    private var lastSentReminderKey: String = ""
    private var dismissedReminderKeys: Set<String> = []
    private var workspaceObservers: [NSObjectProtocol] = []
    private var distributedObservers: [NSObjectProtocol] = []
    private var isSleepingOrLocked = false

    var selectedCity: PrayerCity {
        PrayerCity(
            name: settings.prayerCityName,
            country: settings.prayerCityCountry,
            latitude: settings.prayerCityLatitude,
            longitude: settings.prayerCityLongitude,
            timeZoneIdentifier: settings.prayerCityTimeZoneID
        )
    }

    var activeLocationName: String {
        if settings.prayerUseCustomCoordinates {
            return String(format: "%.2f, %.2f", settings.prayerCustomLatitude, settings.prayerCustomLongitude)
        }
        return selectedCity.name
    }

    var activeCoordinates: (latitude: Double, longitude: Double, timeZone: TimeZone) {
        if settings.prayerUseCustomCoordinates {
            return (
                latitude: max(-66.0, min(66.0, settings.prayerCustomLatitude)),
                longitude: max(-180.0, min(180.0, settings.prayerCustomLongitude)),
                timeZone: .current
            )
        }
        let city = selectedCity
        return (city.latitude, city.longitude, city.timeZone)
    }

    var collapsedIndicatorText: String? {
        guard settings.enablePrayerTimes,
              settings.prayerShowCollapsedIndicator,
              let nextPrayer else { return nil }
        return "\(nextPrayer.prayer.title) \(nextPrayer.formattedTime)"
    }

    init(settings: AppSettings = .shared) {
        self.settings = settings
        migrateSelectedCityIfNeeded()
        setupSleepObservers()
        if settings.enablePrayerTimes {
            recalculateIfNeeded(force: true)
        }
        updateMonitoringState()

        settingsCancellable = settings.objectWillChange
            .debounce(for: .milliseconds(150), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                if self.settings.enablePrayerTimes {
                    self.recalculateIfNeeded()
                }
                self.updateMonitoringState()
            }
    }

    deinit {
        stopMonitoring()
        let wsCenter = NSWorkspace.shared.notificationCenter
        for observer in workspaceObservers {
            wsCenter.removeObserver(observer)
        }
        let distCenter = DistributedNotificationCenter.default()
        for observer in distributedObservers {
            distCenter.removeObserver(observer)
        }
    }

    private func setupSleepObservers() {
        let wsCenter = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.willSleepNotification] {
            workspaceObservers.append(
                wsCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated {
                        self?.isSleepingOrLocked = true
                        self?.stopMonitoring()
                    }
                }
            )
        }
        for name in [NSWorkspace.screensDidWakeNotification, NSWorkspace.didWakeNotification] {
            workspaceObservers.append(
                wsCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        self.isSleepingOrLocked = false
                        if self.settings.enablePrayerTimes {
                            self.recalculateIfNeeded()
                        }
                        self.updateMonitoringState()
                    }
                }
            )
        }
        let distCenter = DistributedNotificationCenter.default()
        distributedObservers.append(
            distCenter.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.isSleepingOrLocked = true
                    self?.stopMonitoring()
                }
            }
        )
        distributedObservers.append(
            distCenter.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.isSleepingOrLocked = false
                    if self.settings.enablePrayerTimes {
                        self.recalculateIfNeeded()
                    }
                    self.updateMonitoringState()
                }
            }
        )
    }

    private func migrateSelectedCityIfNeeded() {
        let currentStoredID = "\(settings.prayerCityName)|\(settings.prayerCityCountry)"
        guard settings.prayerCityID != currentStoredID else { return }
        if let matched = PrayerCity.loadAllCities().first(where: { $0.id == settings.prayerCityID }) {
            settings.prayerCityName = matched.name
            settings.prayerCityCountry = matched.country
            settings.prayerCityLatitude = matched.latitude
            settings.prayerCityLongitude = matched.longitude
            settings.prayerCityTimeZoneID = matched.timeZoneIdentifier
        }
    }

    func stopMonitoring() {
        scheduleWorkItem?.cancel()
        scheduleWorkItem = nil
    }

    func dismissReminder() {
        if let target = activeReminderEntry ?? nextPrayer {
            let key = "\(lastCalculatedDayKey)-\(target.prayer.rawValue)-\(settings.prayerReminderOffsetMinutes)"
            dismissedReminderKeys.insert(key)
        }
        isReminderGlowActive = false
        activeReminderEntry = nil
    }

    func selectCity(_ city: PrayerCity) {
        settings.prayerUseCustomCoordinates = false
        settings.prayerCityID = city.id
        settings.prayerCityName = city.name
        settings.prayerCityCountry = city.country
        settings.prayerCityLatitude = city.latitude
        settings.prayerCityLongitude = city.longitude
        settings.prayerCityTimeZoneID = city.timeZoneIdentifier
        recalculateIfNeeded(force: true)
    }

    func recalculateIfNeeded(force: Bool = false) {
        let now = Date()
        let coords = activeCoordinates
        let dayKey = Self.dayKey(for: now, timeZone: coords.timeZone)
        let configSig = "\(settings.prayerCityID)|\(settings.prayerUseCustomCoordinates)|\(settings.prayerCustomLatitude)|\(settings.prayerCustomLongitude)|\(settings.prayerCalculationMethod.rawValue)"

        if dayKey != lastCalculatedDayKey {
            dismissedReminderKeys.removeAll()
            cachedTomorrowDayKey = ""
            cachedTomorrowFajr = nil
        }

        if force || dayKey != lastCalculatedDayKey || configSig != lastConfigSignature || todaySchedule.isEmpty {
            todaySchedule = PrayerTimesCalculator.calculateSchedule(
                for: now,
                latitude: coords.latitude,
                longitude: coords.longitude,
                timeZone: coords.timeZone,
                method: settings.prayerCalculationMethod
            )
            lastCalculatedDayKey = dayKey
            lastConfigSignature = configSig
            cachedTomorrowDayKey = ""
            cachedTomorrowFajr = nil
        }

        updateNextPrayerAndReminder(now: now, coords: coords)
        updateMonitoringState()
    }

    private func updateMonitoringState() {
        stopMonitoring()
        guard settings.enablePrayerTimes else {
            if isReminderGlowActive { isReminderGlowActive = false }
            return
        }

        if isSleepingOrLocked {
            return
        }

        let delay = nextWakeupDelay(from: Date())
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.recalculateIfNeeded()
            }
        }
        scheduleWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    /// Computes the exact delay until the next meaningful Prayer Times transition (zero 30s polling).
    private func nextWakeupDelay(from now: Date) -> TimeInterval {
        guard let target = nextPrayer else {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = activeCoordinates.timeZone
            if let nextMidnight = cal.nextDate(
                after: now,
                matching: DateComponents(hour: 0, minute: 0, second: 2),
                matchingPolicy: .nextTime
            ) {
                return max(5.0, min(3600.0, nextMidnight.timeIntervalSince(now)))
            }
            return 3600.0
        }

        let remaining = target.date.timeIntervalSince(now)
        var candidates: [TimeInterval] = []

        if remaining > -1 {
            candidates.append(max(1.0, remaining + 1.0))
        }

        if settings.prayerShowCollapsedIndicator {
            let leadSeconds = Double(settings.prayerCollapsedLeadMinutes * 60)
            let untilLeadWindow = remaining - leadSeconds
            if untilLeadWindow > 0.5 {
                candidates.append(untilLeadWindow + 0.5)
            } else if settings.prayerCollapsedDisplayMode == .countdown && remaining > 0 {
                // Only wake once per minute while collapsed countdown is actually displayed.
                let secIntoMinute = remaining.truncatingRemainder(dividingBy: 60.0)
                candidates.append(max(1.0, secIntoMinute > 0.5 ? secIntoMinute : 60.0))
            }
        }

        let offsetSeconds = Double(settings.prayerReminderOffsetMinutes * 60)
        let untilReminder = remaining - offsetSeconds
        if untilReminder > 0.5 {
            candidates.append(untilReminder + 0.5)
        }

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = activeCoordinates.timeZone
        if let nextMidnight = cal.nextDate(
            after: now,
            matching: DateComponents(hour: 0, minute: 0, second: 2),
            matchingPolicy: .nextTime
        ) {
            let untilMidnight = nextMidnight.timeIntervalSince(now)
            if untilMidnight > 0.5 {
                candidates.append(untilMidnight)
            }
        }

        if isReminderGlowActive {
            candidates.append(60.0)
        }

        let chosen = candidates.min() ?? 3600.0
        return max(1.0, min(3600.0, chosen))
    }

    private func updateNextPrayerAndReminder(
        now: Date,
        coords: (latitude: Double, longitude: Double, timeZone: TimeZone)
    ) {
        let upcoming = todaySchedule.first { $0.prayer.isObligatoryPrayer && $0.date > now }
        let target: PrayerEntry?

        if let upcoming {
            target = upcoming
        } else {
            // After Isha: cache tomorrow's Fajr so we don't recalculate every tick.
            var cityCal = Calendar(identifier: .gregorian)
            cityCal.timeZone = coords.timeZone
            let tomorrow = cityCal.date(byAdding: .day, value: 1, to: now) ?? now.addingTimeInterval(86400)
            let tomorrowKey = Self.dayKey(for: tomorrow, timeZone: coords.timeZone)
            if cachedTomorrowDayKey != tomorrowKey || cachedTomorrowFajr == nil {
                let tomorrowSchedule = PrayerTimesCalculator.calculateSchedule(
                    for: tomorrow,
                    latitude: coords.latitude,
                    longitude: coords.longitude,
                    timeZone: coords.timeZone,
                    method: settings.prayerCalculationMethod
                )
                cachedTomorrowDayKey = tomorrowKey
                cachedTomorrowFajr = tomorrowSchedule.first(where: { $0.prayer == .fajr })
            }
            target = cachedTomorrowFajr
        }

        if nextPrayer != target {
            nextPrayer = target
        }

        guard let target else {
            if countdownText != "--" { countdownText = "--" }
            if isReminderGlowActive { isReminderGlowActive = false }
            if activeReminderEntry != nil { activeReminderEntry = nil }
            return
        }

        let remainingSeconds = max(0, target.date.timeIntervalSince(now))
        let newCountdownText = Self.formatCountdown(seconds: remainingSeconds)
        if countdownText != newCountdownText {
            countdownText = newCountdownText
        }

        // Reminder window check
        let offsetSeconds = Double(settings.prayerReminderOffsetMinutes) * 60.0
        let reminderKey = "\(lastCalculatedDayKey)-\(target.prayer.rawValue)-\(settings.prayerReminderOffsetMinutes)"
        let secondsUntilReminder = remainingSeconds - offsetSeconds

        let glowWindowActive = settings.prayerShowNotchGlow
            && !dismissedReminderKeys.contains(reminderKey)
            && secondsUntilReminder <= 0
            && remainingSeconds > 0
            && remainingSeconds <= max(180, offsetSeconds + 60)
        if isReminderGlowActive != glowWindowActive {
            isReminderGlowActive = glowWindowActive
        }
        let nextActiveEntry = glowWindowActive ? target : nil
        if activeReminderEntry != nextActiveEntry {
            activeReminderEntry = nextActiveEntry
        }

        if (settings.prayerNotificationAlert || settings.prayerNotificationSound),
           secondsUntilReminder <= 0,
           secondsUntilReminder > -90,
           lastSentReminderKey != reminderKey {
            lastSentReminderKey = reminderKey
            sendNotification(for: target, offsetMinutes: settings.prayerReminderOffsetMinutes)
        }
    }

    private func sendNotification(for entry: PrayerEntry, offsetMinutes: Int) {
        if settings.prayerNotificationSound {
            NotificationSoundPlayer.play()
        }
        guard settings.prayerNotificationAlert,
              Bundle.main.bundleURL.pathExtension == "app" else { return }

        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            if offsetMinutes == 0 {
                content.title = "\(entry.prayer.title) Time"
                content.body = "It is now \(entry.prayer.title) (\(entry.formattedTime)) in \(self.activeLocationName)."
            } else {
                content.title = "\(entry.prayer.title) in \(offsetMinutes)m"
                content.body = "\(entry.prayer.title) begins at \(entry.formattedTime) in \(self.activeLocationName)."
            }

            let request = UNNotificationRequest(
                identifier: "id.hello.notch.prayer.\(UUID().uuidString)",
                content: content,
                trigger: nil
            )
            center.add(request) { _ in }
        }
    }

    private static func formatCountdown(seconds: TimeInterval) -> String {
        let totalMinutes = Int(ceil(seconds / 60.0))
        if totalMinutes < 60 {
            return "\(max(1, totalMinutes))m"
        }
        let hours = totalMinutes / 60
        let mins = totalMinutes % 60
        if mins == 0 {
            return "\(hours)h"
        }
        return "\(hours)h \(mins)m"
    }

    private static func dayKey(for date: Date, timeZone: TimeZone) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
