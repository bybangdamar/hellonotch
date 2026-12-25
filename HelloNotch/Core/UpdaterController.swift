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

    #if canImport(Sparkle)
    private var sparkleController: SPUStandardUpdaterController!
    private var observation: NSKeyValueObservation?
    #endif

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
        sparkleController.checkForUpdates(nil)
        #else
        if let url = URL(string: "https://github.com/bybangdamar/hellonotch/releases") {
            NSWorkspace.shared.open(url)
        }
        #endif
    }
}

#if canImport(Sparkle)
extension UpdaterController: SPUUpdaterDelegate {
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
        return true
    }
}
#endif
