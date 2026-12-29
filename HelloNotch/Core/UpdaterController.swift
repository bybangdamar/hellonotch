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

    #if canImport(Sparkle)
    private var sparkleController: SPUStandardUpdaterController!
    private var observation: NSKeyValueObservation?
    private var isUserInitiatedCheck = false
    private var modalLoweredForUpdater = false
    #endif

    private var currentShortVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    override init() {
        super.init()
        #if canImport(Sparkle)
        self.isSparkleIntegrated = true
        self.sparkleController = SPUStandardUpdaterController(
            startingUpdater: true,
            updaterDelegate: self,
            userDriverDelegate: self
        )
        self.canCheckForUpdates = sparkleController.updater.canCheckForUpdates
        self.observation = sparkleController.updater.observe(\.canCheckForUpdates, options: [.new]) { [weak self] updater, _ in
            Task { @MainActor [weak self] in
                self?.canCheckForUpdates = updater.canCheckForUpdates
            }
        }
        #else
        self.isSparkleIntegrated = false
        self.canCheckForUpdates = true
        #endif
    }

    func checkForUpdates() {
        #if canImport(Sparkle)
        NSApp.activate(ignoringOtherApps: true)
        beginModalElevationIfNeeded()

        // If Sparkle already has a session in progress, surface its window so the user isn't stuck with a dead button.
        if sparkleController.updater.sessionInProgress {
            sparkleController.checkForUpdates(nil)
            return
        }

        isUserInitiatedCheck = true
        isCheckingForUpdates = true
        lastStatusMessage = nil
        lastStatusIsError = false
        sparkleController.checkForUpdates(nil)
        #else
        if let url = URL(string: "https://github.com/bybangdamar/hellonotch/releases") {
            NSWorkspace.shared.open(url)
        }
        #endif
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
}

#if canImport(Sparkle)
extension UpdaterController: SPUUpdaterDelegate {
    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        isCheckingForUpdates = false
        lastStatusMessage = "Update available: v\(item.displayVersionString)"
        lastStatusIsError = false
        NSApp.activate(ignoringOtherApps: true)
        beginModalElevationIfNeeded()
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: Error) {
        isCheckingForUpdates = false
        if isUserInitiatedCheck {
            lastStatusMessage = "You're up to date (v\(currentShortVersion))"
            lastStatusIsError = false
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: Error?) {
        isCheckingForUpdates = false
        endModalElevationIfNeeded()

        if let error, isUserInitiatedCheck {
            let nsError = error as NSError
            // Ignore Sparkle's "no update found" and user cancel codes.
            if nsError.domain == SUSparkleErrorDomain && (nsError.code == 1001 || nsError.code == 4007) {
                // Handled cleanly in updaterDidNotFindUpdate / user cancel.
            } else {
                lastStatusMessage = "Update check failed"
                lastStatusIsError = true
            }
        }
        isUserInitiatedCheck = false
    }

    func updaterWillRelaunchApplication(_ updater: SPUUpdater) {
        AppDelegate.prepareForSparkleRelaunch()
    }
}

extension UpdaterController: SPUStandardUserDriverDelegate {
    var supportsGentleScheduledUpdateReminders: Bool {
        true
    }

    func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem,
        andInImmediateFocus immediateFocus: Bool
    ) -> Bool {
        NSApp.activate(ignoringOtherApps: true)
        beginModalElevationIfNeeded()
        return true
    }
}
#endif
