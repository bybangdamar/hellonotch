import AppKit
import Combine
import Foundation

#if canImport(Sparkle)
import Sparkle
#endif

@MainActor
final class UpdaterController: NSObject, ObservableObject {
    @Published private(set) var canCheckForUpdates = false
    @Published private(set) var isSparkleIntegrated = false
    @Published private(set) var isCheckingForUpdates = false
    @Published private(set) var lastStatusMessage: String?
    @Published private(set) var lastStatusIsError = false
    @Published private(set) var availableUpdateVersion: String?
    @Published private(set) var availableUpdateBuild: String?
    @Published private(set) var availableUpdateNotes: String?
    @Published var automaticallyChecksForUpdates: Bool = true {
        didSet {
            guard !isSyncingPreferences, oldValue != automaticallyChecksForUpdates else { return }
            AppSettings.shared.automaticallyChecksForUpdates = automaticallyChecksForUpdates
            if automaticallyChecksForUpdates {
                scheduleInitialWeeklyCheckIfNeeded()
            } else {
                initialCheckWorkItem?.cancel()
                initialCheckWorkItem = nil
            }
        }
    }
    @Published var automaticallyDownloadsUpdates: Bool = false {
        didSet {
            guard !isSyncingPreferences, oldValue != automaticallyDownloadsUpdates else { return }
            UserDefaults.standard.set(automaticallyDownloadsUpdates, forKey: "SUAutomaticallyUpdate")
            #if canImport(Sparkle)
            sparkleController?.updater.automaticallyDownloadsUpdates = automaticallyDownloadsUpdates
            #endif
        }
    }

    var hasAvailableUpdate: Bool {
        guard let version = availableUpdateVersion, !version.isEmpty else { return false }
        return version != AppSettings.shared.skippedUpdateVersion
    }

    var shouldShowMiniNotchUpdate: Bool {
        guard hasAvailableUpdate,
              AppSettings.shared.showUpdateBannerInMiniNotch,
              let version = availableUpdateVersion else {
            return false
        }
        return version != AppSettings.shared.dismissedMiniNotchVersion
    }

    #if canImport(Sparkle)
    private var sparkleController: SPUStandardUpdaterController?
    private var observation: NSKeyValueObservation?
    private var isUserInitiatedCheck = false
    private var modalLoweredForUpdater = false
    #endif
    private var isSyncingPreferences = false
    private var initialCheckWorkItem: DispatchWorkItem?
    private var settingsCancellable: AnyCancellable?

    override init() {
        super.init()
        #if canImport(Sparkle)
        self.isSparkleIntegrated = true
        self.canCheckForUpdates = true

        // Default auto-download to false so metered/tethered connections are respected.
        if UserDefaults.standard.object(forKey: "SUAutomaticallyUpdate") == nil {
            UserDefaults.standard.set(false, forKey: "SUAutomaticallyUpdate")
        }

        isSyncingPreferences = true
        self.automaticallyChecksForUpdates = AppSettings.shared.automaticallyChecksForUpdates
        self.automaticallyDownloadsUpdates = UserDefaults.standard.bool(forKey: "SUAutomaticallyUpdate")
        isSyncingPreferences = false

        scheduleInitialWeeklyCheckIfNeeded()
        #else
        self.isSparkleIntegrated = false
        self.canCheckForUpdates = true
        #endif

        settingsCancellable = AppSettings.shared.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
    }

    #if canImport(Sparkle)
    @discardableResult
    private func ensureSparkleController() -> SPUStandardUpdaterController {
        if let existing = sparkleController {
            return existing
        }

        let controller = SPUStandardUpdaterController(
            startingUpdater: false,
            updaterDelegate: self,
            userDriverDelegate: self
        )
        let updater = controller.updater
        // Govern background checks strictly by our weekly Monday catch-up schedule.
        updater.automaticallyChecksForUpdates = false
        updater.updateCheckInterval = 604_800
        updater.automaticallyDownloadsUpdates = UserDefaults.standard.bool(forKey: "SUAutomaticallyUpdate")

        try? updater.start()

        self.sparkleController = controller
        self.canCheckForUpdates = updater.canCheckForUpdates
        self.observation = updater.observe(\.canCheckForUpdates, options: [.new]) { [weak self] observedUpdater, _ in
            Task { @MainActor [weak self] in
                self?.canCheckForUpdates = observedUpdater.canCheckForUpdates
            }
        }
        return controller
    }
    #endif

    deinit {
        initialCheckWorkItem?.cancel()
        initialCheckWorkItem = nil
    }

    /// Quiet weekly Monday catch-up rule:
    /// - Runs only if `automaticallyChecksForUpdates == true`, AND
    /// - Either today is Monday and we haven't succeeded today, OR
    /// - `lastSuccessfulUpdateCheckDate` is nil or at least 7 days ago.
    private func shouldRunWeeklyUpdateCheck(now: Date = Date()) -> Bool {
        guard automaticallyChecksForUpdates else { return false }
        guard let lastCheck = AppSettings.shared.lastSuccessfulUpdateCheckDate else {
            return true
        }
        let calendar = Calendar.current
        let isMonday = calendar.component(.weekday, from: now) == 2
        if isMonday && !calendar.isDate(lastCheck, inSameDayAs: now) {
            return true
        }
        return now.timeIntervalSince(lastCheck) >= 7 * 86_400
    }

    private func scheduleInitialWeeklyCheckIfNeeded() {
        #if canImport(Sparkle)
        initialCheckWorkItem?.cancel()
        initialCheckWorkItem = nil
        guard automaticallyChecksForUpdates else { return }

        // Wait 5 minutes after launch before evaluating the weekly catch-up check.
        // Do NOT instantiate Sparkle unless a check is actually due.
        let workItem = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self,
                      self.automaticallyChecksForUpdates,
                      self.shouldRunWeeklyUpdateCheck() else { return }
                let controller = self.ensureSparkleController()
                guard !controller.updater.sessionInProgress else { return }
                self.isUserInitiatedCheck = false
                controller.updater.checkForUpdatesInBackground()
            }
        }
        initialCheckWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 300.0, execute: workItem)
        #endif
    }

    func checkForUpdates() {
        #if canImport(Sparkle)
        let controller = ensureSparkleController()
        NSApp.activate(ignoringOtherApps: true)
        beginModalElevationIfNeeded()

        // If Sparkle already has a session in progress, surface its window so the user isn't stuck with a dead button.
        if controller.updater.sessionInProgress {
            controller.checkForUpdates(nil)
            return
        }

        isUserInitiatedCheck = true
        isCheckingForUpdates = true
        lastStatusMessage = nil
        lastStatusIsError = false
        controller.checkForUpdates(nil)
        #else
        if let url = URL(string: "https://github.com/bybangdamar/hellonotch/releases") {
            NSWorkspace.shared.open(url)
        }
        #endif
    }

    func installAvailableUpdate() {
        checkForUpdates()
    }

    func dismissMiniNotchUpdate() {
        guard let version = availableUpdateVersion, !version.isEmpty else { return }
        AppSettings.shared.dismissedMiniNotchVersion = version
        objectWillChange.send()
    }

    func skipCurrentUpdate() {
        guard let version = availableUpdateVersion, !version.isEmpty else { return }
        AppSettings.shared.skippedUpdateVersion = version
        lastStatusMessage = nil
        lastStatusIsError = false
        objectWillChange.send()
    }

    #if canImport(Sparkle)
    private func beginModalElevationIfNeeded() {
        guard !modalLoweredForUpdater else { return }
        modalLoweredForUpdater = true
        NotificationCenter.default.post(name: .notchZoneModalWillBegin, object: nil)
    }

    private func endModalElevationIfNeeded() {
        guard modalLoweredForUpdater else { return }
        modalLoweredForUpdater = false
        NotificationCenter.default.post(name: .notchZoneModalDidEnd, object: nil)
    }
    #endif

    /// Extracts up to 3 concise plain-text highlight lines from an appcast HTML/text description
    /// without invoking WebKit or NSAttributedString HTML parsers.
    private static func extractPlainHighlights(from rawDescription: String?) -> String? {
        guard let rawDescription, !rawDescription.isEmpty else { return nil }
        let withLineBreaks = rawDescription
            .replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "</(p|li|h[1-6]|div)>", with: "\n", options: [.regularExpression, .caseInsensitive])
        let stripped = withLineBreaks
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")

        let lines = stripped
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .prefix(3)

        guard !lines.isEmpty else { return nil }
        return lines.joined(separator: "\n")
    }
}

#if canImport(Sparkle)
extension UpdaterController: SPUUpdaterDelegate {
    nonisolated func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        let version = item.displayVersionString
        let build = item.versionString
        let notes = item.itemDescription
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.isCheckingForUpdates = false
            AppSettings.shared.lastSuccessfulUpdateCheckDate = Date()
            self.availableUpdateVersion = version
            self.availableUpdateBuild = build
            self.availableUpdateNotes = Self.extractPlainHighlights(from: notes)
            self.lastStatusIsError = false
            if self.isUserInitiatedCheck {
                self.lastStatusMessage = "Update available: v\(version)"
                NSApp.activate(ignoringOtherApps: true)
                self.beginModalElevationIfNeeded()
            }
        }
    }

    nonisolated func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: Error) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.isCheckingForUpdates = false
            AppSettings.shared.lastSuccessfulUpdateCheckDate = Date()
            self.availableUpdateVersion = nil
            self.availableUpdateBuild = nil
            self.availableUpdateNotes = nil
            if self.isUserInitiatedCheck {
                self.lastStatusMessage = "You're up to date"
                self.lastStatusIsError = false
                NSApp.activate(ignoringOtherApps: true)
            }
        }
    }

    nonisolated func updater(_ updater: SPUUpdater, userDidSkipThisVersion item: SUAppcastItem) {
        let version = item.displayVersionString
        Task { @MainActor [weak self] in
            guard let self else { return }
            AppSettings.shared.skippedUpdateVersion = version
            self.lastStatusMessage = nil
            self.lastStatusIsError = false
            self.objectWillChange.send()
        }
    }

    nonisolated func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: Error?) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.isCheckingForUpdates = false
            self.endModalElevationIfNeeded()

            if let error, self.isUserInitiatedCheck {
                let nsError = error as NSError
                // Ignore Sparkle's "no update found" and user cancel codes.
                if nsError.domain == SUSparkleErrorDomain && (nsError.code == 1001 || nsError.code == 4007) {
                    // Handled cleanly in updaterDidNotFindUpdate / user cancel.
                } else {
                    self.lastStatusMessage = "Update check failed"
                    self.lastStatusIsError = true
                }
            }
            self.isUserInitiatedCheck = false
        }
    }

    nonisolated func updaterWillRelaunchApplication(_ updater: SPUUpdater) {
        Task { @MainActor in
            AppDelegate.prepareForSparkleRelaunch()
        }
    }
}

extension UpdaterController: SPUStandardUserDriverDelegate {
    nonisolated var supportsGentleScheduledUpdateReminders: Bool {
        true
    }

    nonisolated func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem,
        andInImmediateFocus immediateFocus: Bool
    ) -> Bool {
        // Keep background checks completely silent; updates surface passively in Notch Bar, Menu Bar, and About.
        return false
    }
}
#endif
