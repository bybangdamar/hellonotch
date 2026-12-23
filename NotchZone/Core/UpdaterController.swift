import AppKit
import Combine
import Foundation

#if canImport(Sparkle)
import Sparkle
#endif

@MainActor
final class UpdaterController: ObservableObject {
    @Published private(set) var canCheckForUpdates = false
    @Published private(set) var isSparkleIntegrated = false

    #if canImport(Sparkle)
    private let sparkleController: SPUStandardUpdaterController
    private var observation: NSKeyValueObservation?
    #endif

    init() {
        #if canImport(Sparkle)
        self.isSparkleIntegrated = true
        self.sparkleController = SPUStandardUpdaterController(
            startingUpdater: true,
            updaterDelegate: nil,
            userDriverDelegate: nil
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
        if let url = URL(string: "https://github.com/bybangdamar/notchzone/releases") {
            NSWorkspace.shared.open(url)
        }
        #endif
    }
}
