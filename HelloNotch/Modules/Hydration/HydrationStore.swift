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
    private var checkTimer: Timer?
    private var dayChangeObserver: NSObjectProtocol?
    private var settingsCancellable: AnyCancellable?

    init(settings: AppSettings = .shared) {
        self.settings = settings
        self.glassesCount = defaults.integer(forKey: countKey)

        let storedTimestamp = defaults.double(forKey: lastDrinkTimestampKey)
        self.lastDrinkDate = storedTimestamp > 0 ? Date(timeIntervalSince1970: storedTimestamp) : Date()

        resetIfNewDay()
        observeDayChange()
        updateMonitoringState()

        settingsCancellable = settings.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    self?.updateMonitoringState()
                }
            }
    }

    deinit {
        stopMonitoring()
        if let dayChangeObserver {
            NotificationCenter.default.removeObserver(dayChangeObserver)
        }
    }

    func stopMonitoring() {
        checkTimer?.invalidate()
        checkTimer = nil
    }

    var nextReminderDate: Date {
        let intervalSeconds = TimeInterval(max(15, settings.hydrationIntervalMinutes) * 60)
        return lastDrinkDate.addingTimeInterval(intervalSeconds)
    }

    var isGoalReached: Bool {
        glassesCount >= max(1, settings.hydrationDailyGoal)
    }

    func isDue(at now: Date = Date()) -> Bool {
        guard settings.enableHydration, !isGoalReached else { return false }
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
    }

    func removeGlass() {
        resetIfNewDay()
        glassesCount = max(0, glassesCount - 1)
        persist()
    }

    func resetToday() {
        glassesCount = 0
        lastDrinkDate = Date()
        isReminderDue = false
        defaults.set(Self.dayString(for: Date()), forKey: dateKey)
        persist()
    }

    func dismissReminder() {
        isReminderDue = false
        lastDrinkDate = Date()
        persist()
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
            }
        }
    }

    private func updateMonitoringState() {
        if settings.enableHydration {
            if checkTimer == nil {
                let timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        self?.evaluateReminder()
                    }
                }
                timer.tolerance = 3
                checkTimer = timer
            }
            evaluateReminder()
        } else {
            stopMonitoring()
            isReminderDue = false
        }
    }

    private func evaluateReminder() {
        resetIfNewDay()
        guard settings.enableHydration else { return }
        guard glassesCount < settings.hydrationDailyGoal else {
            isReminderDue = false
            return
        }

        let hour = Calendar.current.component(.hour, from: Date())
        let startHour = settings.hydrationStartHour
        let endHour = settings.hydrationEndHour
        let inActiveHours: Bool
        if startHour <= endHour {
            inActiveHours = hour >= startHour && hour < endHour
        } else {
            inActiveHours = hour >= startHour || hour < endHour
        }
        guard inActiveHours else { return }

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
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "Time to drink water"
            content.body = "Stay hydrated — log a glass in Hello Notch."
            if self.settings.hydrationNotificationSound {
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
