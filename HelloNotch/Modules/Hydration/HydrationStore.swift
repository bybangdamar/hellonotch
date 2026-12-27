import AppKit
import Combine
import Foundation
import UserNotifications

final class HydrationStore: ObservableObject {
    @Published private(set) var glassesCount: Int
    @Published private(set) var isReminderDue = false

    private let settings: AppSettings
    private let defaults = UserDefaults.standard
    private let countKey = "hydration.glassesCount"
    private let dateKey = "hydration.lastResetDate"
    private let lastDrinkTimestampKey = "hydration.lastDrinkTimestamp"

    private var lastDrinkDate: Date
    private var reminderWorkItem: DispatchWorkItem?
    private var dayChangeObserver: NSObjectProtocol?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var distributedObservers: [NSObjectProtocol] = []
    private var isSleepingOrLocked = false
    private var settingsCancellable: AnyCancellable?

    init(settings: AppSettings = .shared) {
        self.settings = settings
        self.glassesCount = defaults.integer(forKey: countKey)

        let storedTimestamp = defaults.double(forKey: lastDrinkTimestampKey)
        self.lastDrinkDate = storedTimestamp > 0 ? Date(timeIntervalSince1970: storedTimestamp) : Date()

        resetIfNewDay()
        observeDayChange()
        setupSleepObservers()
        updateMonitoringState()

        settingsCancellable = settings.objectWillChange
            .debounce(for: .milliseconds(150), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateMonitoringState()
            }
    }

    deinit {
        stopMonitoring()
        if let dayChangeObserver {
            NotificationCenter.default.removeObserver(dayChangeObserver)
        }
        let wsCenter = NSWorkspace.shared.notificationCenter
        for observer in workspaceObservers {
            wsCenter.removeObserver(observer)
        }
        let distCenter = DistributedNotificationCenter.default()
        for observer in distributedObservers {
            distCenter.removeObserver(observer)
        }
    }

    func stopMonitoring() {
        reminderWorkItem?.cancel()
        reminderWorkItem = nil
    }

    var nextReminderDate: Date {
        let intervalSeconds = TimeInterval(max(15, settings.hydrationIntervalMinutes) * 60)
        return lastDrinkDate.addingTimeInterval(intervalSeconds)
    }

    var isGoalReached: Bool {
        glassesCount >= max(1, settings.hydrationDailyGoal)
    }

    func isWithinActiveHours(at date: Date = Date()) -> Bool {
        let hour = Calendar.current.component(.hour, from: date)
        let startHour = settings.hydrationStartHour
        let endHour = settings.hydrationEndHour
        if startHour <= endHour {
            return hour >= startHour && hour < endHour
        }
        return hour >= startHour || hour < endHour
    }

    func isDue(at now: Date = Date()) -> Bool {
        guard settings.enableHydration, !isGoalReached, isWithinActiveHours(at: now) else { return false }
        return isReminderDue || nextReminderDate.timeIntervalSince(now) <= 0
    }

    func formattedCountdown(at now: Date) -> String {
        if isGoalReached {
            return "Goal reached"
        }
        let remaining = nextReminderDate.timeIntervalSince(now)
        if remaining <= 0 || isReminderDue {
            return "Time to drink"
        }
        let total = Int(ceil(remaining))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }

    var progress: Double {
        let goal = max(1, settings.hydrationDailyGoal)
        return min(1.0, Double(glassesCount) / Double(goal))
    }

    func addGlass() {
        resetIfNewDay()
        glassesCount += 1
        lastDrinkDate = Date()
        isReminderDue = false
        persist()
        updateMonitoringState()
    }

    func removeGlass() {
        resetIfNewDay()
        glassesCount = max(0, glassesCount - 1)
        persist()
        updateMonitoringState()
    }

    func resetToday() {
        glassesCount = 0
        lastDrinkDate = Date()
        isReminderDue = false
        defaults.set(Self.dayString(for: Date()), forKey: dateKey)
        persist()
        updateMonitoringState()
    }

    func dismissReminder() {
        isReminderDue = false
        lastDrinkDate = Date()
        persist()
        updateMonitoringState()
    }

    private func persist() {
        defaults.set(glassesCount, forKey: countKey)
        defaults.set(lastDrinkDate.timeIntervalSince1970, forKey: lastDrinkTimestampKey)
        defaults.set(Self.dayString(for: Date()), forKey: dateKey)
    }

    private func resetIfNewDay() {
        let today = Self.dayString(for: Date())
        let storedDay = defaults.string(forKey: dateKey)
        if storedDay != today {
            glassesCount = 0
            isReminderDue = false
            lastDrinkDate = Date()
            persist()
        }
    }

    private func observeDayChange() {
        dayChangeObserver = NotificationCenter.default.addObserver(
            forName: .NSCalendarDayChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.resetIfNewDay()
                self?.updateMonitoringState()
            }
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
                        self?.isSleepingOrLocked = false
                        self?.updateMonitoringState()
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
                    self?.isSleepingOrLocked = false
                    self?.updateMonitoringState()
                }
            }
        )
    }

    private func updateMonitoringState() {
        stopMonitoring()

        guard settings.enableHydration else {
            if isReminderDue { isReminderDue = false }
            return
        }

        if isSleepingOrLocked {
            return
        }

        evaluateReminder()
        scheduleNextEvaluation()
    }

    private func scheduleNextEvaluation() {
        guard settings.enableHydration, !isSleepingOrLocked, !isGoalReached else { return }

        let now = Date()
        let nextDelay: TimeInterval
        if isWithinActiveHours(at: now) {
            if isReminderDue {
                // While due, check at the top of the next hour so off-hours automatically dismisses it.
                nextDelay = secondsUntilNextHour(from: now)
            } else {
                let remaining = nextReminderDate.timeIntervalSince(now)
                nextDelay = max(1.0, min(remaining + 0.25, secondsUntilNextHour(from: now)))
            }
        } else {
            // Outside active hours: sleep quietly until the next hour boundary (zero 15s wakeups).
            nextDelay = secondsUntilNextHour(from: now)
        }

        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.updateMonitoringState()
            }
        }
        reminderWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + nextDelay, execute: item)
    }

    private func secondsUntilNextHour(from now: Date) -> TimeInterval {
        if let nextHour = Calendar.current.nextDate(
            after: now,
            matching: DateComponents(minute: 0, second: 1),
            matchingPolicy: .nextTime
        ) {
            return max(5.0, nextHour.timeIntervalSince(now))
        }
        return 1800.0
    }

    private func evaluateReminder() {
        resetIfNewDay()
        guard settings.enableHydration else { return }
        guard glassesCount < settings.hydrationDailyGoal else {
            isReminderDue = false
            return
        }

        guard isWithinActiveHours(at: Date()) else {
            if isReminderDue {
                isReminderDue = false
            }
            return
        }

        let intervalSeconds = TimeInterval(max(15, settings.hydrationIntervalMinutes) * 60)
        if Date().timeIntervalSince(lastDrinkDate) >= intervalSeconds {
            if !isReminderDue {
                isReminderDue = true
                sendHydrationNotificationIfEnabled()
            }
        }
    }

    private func sendHydrationNotificationIfEnabled() {
        if settings.hydrationNotificationSound {
            NSSound(named: "Tink")?.play()
        }

        guard settings.hydrationNotificationAlert,
              Bundle.main.bundleURL.pathExtension == "app" else { return }

        let center = UNUserNotificationCenter.current()
        let playSound = settings.hydrationNotificationSound
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "Time to drink water"
            content.body = "Stay hydrated — log a glass in Hello Notch."
            if playSound {
                content.sound = .default
            }

            let request = UNNotificationRequest(
                identifier: "id.hello.notch.hydration.\(UUID().uuidString)",
                content: content,
                trigger: nil
            )
            center.add(request) { _ in }
        }
    }

    private static func dayString(for date: Date) -> String {
        let components = Calendar.current.dateComponents([.year, .month, .day], from: date)
        let y = components.year ?? 0
        let m = components.month ?? 0
        let d = components.day ?? 0
        return String(format: "%04d-%02d-%02d", y, m, d)
    }
}
