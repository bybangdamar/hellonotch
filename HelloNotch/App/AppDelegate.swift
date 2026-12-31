import AppKit
import Combine
import Foundation
import SwiftUI

extension Notification.Name {
    static let notchZoneMenuBarVisibilityChanged = Notification.Name("notchZoneMenuBarVisibilityChanged")
    static let notchMenuOrderPreviewChanged = Notification.Name("notchMenuOrderPreviewChanged")
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private static var allowExplicitQuit = false

    /// Clears only disposable caches & temp files once per build version change.
    /// Never touches user data (Pictures/Hello Notch, Scan to Send received files,
    /// Clipboard history, Teleprompter scripts, or active UserDefaults).
    private func performPostUpdateCleanupIfNeeded() {
        let currentBuild = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        guard !currentBuild.isEmpty else { return }

        let defaults = UserDefaults.standard
        let lastBuildKey = "lastRunBuildVersion"
        let previousBuild = defaults.string(forKey: lastBuildKey)
        guard previousBuild != currentBuild else { return }
        defaults.set(currentBuild, forKey: lastBuildKey)

        // Also runs on first launch after upgrading from builds that did not store lastRunBuildVersion.
        // On a fresh install, these disposable cache directories are empty so this is a safe no-op.
        URLCache.shared.removeAllCachedResponses()

        let bundleID = Bundle.main.bundleIdentifier ?? "id.hello.notch"
        DispatchQueue.global(qos: .utility).async {
            let fm = FileManager.default

            // 1. ~/Library/Caches/<bundleID>/
            if let cachesBase = fm.urls(for: .cachesDirectory, in: .userDomainMask).first {
                let appCacheDir = cachesBase.appendingPathComponent(bundleID, isDirectory: true)
                Self.removeDirectoryContents(at: appCacheDir, fileManager: fm)
            }

            // 2. ~/Library/Application Support/Hello Notch/LyricsCache/
            if let appSupportBase = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
                let lyricsCacheDir = appSupportBase
                    .appendingPathComponent("Hello Notch", isDirectory: true)
                    .appendingPathComponent("LyricsCache", isDirectory: true)
                Self.removeDirectoryContents(at: lyricsCacheDir, fileManager: fm)
            }

            // 3. ~/Documents/Hello Notch/.incoming/ (abandoned Scan to Send .part files only)
            LocalReceiveFileStorage.cleanupIncomingStagingDirectory()

            // 4. Temp Dropzone_*.zip archives in temporaryDirectory
            let tempDir = fm.temporaryDirectory
            if let tempFiles = try? fm.contentsOfDirectory(
                at: tempDir,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) {
                for url in tempFiles where url.lastPathComponent.hasPrefix("Dropzone_") && url.pathExtension.lowercased() == "zip" {
                    try? fm.removeItem(at: url)
                }
            }
        }
    }

    private nonisolated static func removeDirectoryContents(at directory: URL, fileManager: FileManager) {
        guard let contents = try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: []
        ) else {
            return
        }
        for url in contents {
            try? fileManager.removeItem(at: url)
        }
    }

    static func requestExplicitQuit() {
        allowExplicitQuit = true
        NSApp.terminate(nil)
    }

    static func prepareForSparkleRelaunch() {
        allowExplicitQuit = true
    }

    let settings = AppSettings.shared
    let notchState = NotchState()

    private var _mirrorCameraManager: MirrorCameraManager?
    var mirrorCameraManager: MirrorCameraManager {
        if let existing = _mirrorCameraManager { return existing }
        let created = MirrorCameraManager()
        _mirrorCameraManager = created
        return created
    }

    private var _mirrorPopOutController: MirrorPopOutWindowController?
    private var mirrorPopOutController: MirrorPopOutWindowController {
        if let existing = _mirrorPopOutController { return existing }
        let created = MirrorPopOutWindowController(
            cameraManager: mirrorCameraManager,
            settings: settings
        )
        _mirrorPopOutController = created
        return created
    }

    private var _teleprompterPopOutController: TeleprompterPopOutWindowController?
    private var teleprompterPopOutController: TeleprompterPopOutWindowController {
        if let existing = _teleprompterPopOutController { return existing }
        let created = TeleprompterPopOutWindowController(
            store: teleprompterStore,
            settings: settings
        )
        _teleprompterPopOutController = created
        return created
    }

    private var _fullscreenLyricsController: FullscreenLyricsWindowController?
    private var fullscreenLyricsController: FullscreenLyricsWindowController {
        if let existing = _fullscreenLyricsController { return existing }
        let created = FullscreenLyricsWindowController(
            store: musicStore,
            settings: settings,
            onDidCoverNotch: { [weak self] in
                self?.notchState.collapse()
            },
            onWillRevealFullNotch: { [weak self] in
                guard let self, self.settings.musicModuleEnabled else { return }
                self.notchWindowController?.expandAndFocus(module: .music, holdDuration: 5.0)
            }
        )
        _fullscreenLyricsController = created
        return created
    }

    private(set) lazy var shelfStore = ShelfStore(settings: settings)
    private(set) lazy var localReceiveStore = LocalReceiveStore(settings: settings)
    private(set) lazy var clipboardStore = ClipboardStore(settings: settings)
    private(set) lazy var timersStore = TimersStore(settings: settings)
    private(set) lazy var hydrationStore = HydrationStore(settings: settings)
    private(set) lazy var teleprompterStore = TeleprompterStore(settings: settings)
    private(set) lazy var prayerTimesStore = PrayerTimesStore(settings: settings)
    private(set) lazy var batteryManager = BatteryManager(settings: settings)
    private(set) lazy var caffeineManager = CaffeineManager(settings: settings)
    private(set) lazy var musicStore = MusicStore(settings: settings)
    private(set) lazy var updaterController = UpdaterController()

    private var notchWindowController: NotchWindowController?
    private var secondaryNotchControllers: [CGDirectDisplayID: NotchWindowController] = [:]
    private var statusItem: NSStatusItem?
    private var preferencesWindow: NSWindow?
    private var preferencesCloseObserver: NSObjectProtocol?
    private var menuBarObserver: NSObjectProtocol?
    private var screenParamsObserver: NSObjectProtocol?
    private var displayModeCancellable: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        if promptInstallIfRunningFromDMG() {
            return
        }

        performPostUpdateCleanupIfNeeded()

        if settings.isEnabled(settings.defaultModule) {
            notchState.activeModule = settings.defaultModule
        } else if let first = settings.enabledModules.first {
            notchState.activeModule = first
        }

        caffeineManager.bindBatteryManager(batteryManager)

        let controller = NotchWindowController(
            state: notchState,
            settings: settings,
            shelfStore: shelfStore,
            localReceiveStore: localReceiveStore,
            clipboardStore: clipboardStore,
            timersStore: timersStore,
            mirrorCameraProvider: { [weak self] in
                guard let self else { return MirrorCameraManager() }
                return self.mirrorCameraManager
            },
            mirrorCameraIfLoaded: { [weak self] in
                self?._mirrorCameraManager
            },
            hydrationStore: hydrationStore,
            teleprompterStore: teleprompterStore,
            prayerTimesStore: prayerTimesStore,
            batteryManager: batteryManager,
            caffeineManager: caffeineManager,
            musicStore: musicStore,
            updaterController: updaterController,
            onOpenMirrorPopOut: { [weak self] in
                self?.mirrorPopOutController.open()
            },
            onCloseMirrorPopOut: { [weak self] in
                self?._mirrorPopOutController?.close()
            },
            onOpenTeleprompterPopOut: { [weak self] in
                self?.teleprompterPopOutController.open()
            },
            isTeleprompterPopOutOpen: { [weak self] in
                self?._teleprompterPopOutController?.isOpen ?? false
            },
            onOpenFullscreenLyrics: { [weak self] in
                guard let self else { return }
                let sourceRect = self.notchWindowController?.currentExpandedScreenRect()
                let sourceScreen = self.notchWindowController?.panel.screen
                self.fullscreenLyricsController.open(fromScreenRect: sourceRect, onScreen: sourceScreen)
            },
            onOpenPreferences: { [weak self] in
                self?.openPreferences()
            }
        )
        self.notchWindowController = controller
        notchState.playHelloIntro()
        controller.show()
        syncSecondaryDisplayControllers()

        screenParamsObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.syncSecondaryDisplayControllers()
            }
        }

        displayModeCancellable = settings.objectWillChange
            .debounce(for: .milliseconds(80), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.syncSecondaryDisplayControllers()
                    if !self.settings.musicModuleEnabled && (self._fullscreenLyricsController?.isOpen ?? false) {
                        self._fullscreenLyricsController?.close()
                    }
                }
            }

        updateStatusBarVisibility()
        menuBarObserver = NotificationCenter.default.addObserver(
            forName: .notchZoneMenuBarVisibilityChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.updateStatusBarVisibility()
            }
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // Prevent accidental quitting via Cmd+Q; allow quitting only via explicit Quit button.
        return Self.allowExplicitQuit ? .terminateNow : .terminateCancel
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let menuBarObserver {
            NotificationCenter.default.removeObserver(menuBarObserver)
        }
        if let preferencesCloseObserver {
            NotificationCenter.default.removeObserver(preferencesCloseObserver)
        }
        if let screenParamsObserver {
            NotificationCenter.default.removeObserver(screenParamsObserver)
        }
        displayModeCancellable?.cancel()
        displayModeCancellable = nil
        tearDownSecondaryDisplayControllers()
        _mirrorCameraManager?.forceStop()
        shelfStore.performQuitCleanup()
        localReceiveStore.stopSession()
        clipboardStore.performQuitCleanup()
        clipboardStore.stopMonitoring()
        timersStore.stopTimer()
        hydrationStore.stopMonitoring()
        teleprompterStore.stopAll()
        prayerTimesStore.stopMonitoring()
        batteryManager.stopMonitoring()
        caffeineManager.deactivate()
        _fullscreenLyricsController?.close()
        musicStore.stopAll()
        notchWindowController?.tearDown()
    }

    private func syncSecondaryDisplayControllers() {
        guard settings.displaySupportMode == .allDisplays else {
            tearDownSecondaryDisplayControllers()
            return
        }

        let primaryID = NSScreen.screens.first?.displayID
        let secondaryScreens = NSScreen.screens.filter { screen in
            guard let id = screen.displayID else { return false }
            return id != primaryID
        }
        let desiredIDs = Set(secondaryScreens.compactMap(\.displayID))

        for (id, controller) in secondaryNotchControllers where !desiredIDs.contains(id) {
            controller.panel.orderOut(nil)
            controller.tearDown()
            secondaryNotchControllers.removeValue(forKey: id)
        }

        for screen in secondaryScreens {
            guard let displayID = screen.displayID,
                  secondaryNotchControllers[displayID] == nil else { continue }
            let secondaryState = NotchState(metrics: NotchGeometry.metrics(for: screen))
            secondaryState.activeModule = notchState.activeModule
            let controller = NotchWindowController(
                state: secondaryState,
                settings: settings,
                shelfStore: shelfStore,
                localReceiveStore: localReceiveStore,
                clipboardStore: clipboardStore,
                timersStore: timersStore,
                mirrorCameraProvider: { [weak self] in
                    guard let self else { return MirrorCameraManager() }
                    return self.mirrorCameraManager
                },
                mirrorCameraIfLoaded: { [weak self] in
                    self?._mirrorCameraManager
                },
                hydrationStore: hydrationStore,
                teleprompterStore: teleprompterStore,
                prayerTimesStore: prayerTimesStore,
                batteryManager: batteryManager,
                caffeineManager: caffeineManager,
                musicStore: musicStore,
                updaterController: updaterController,
                onOpenMirrorPopOut: { [weak self] in
                    self?.mirrorPopOutController.open()
                },
                onCloseMirrorPopOut: { [weak self] in
                    self?._mirrorPopOutController?.close()
                },
                onOpenTeleprompterPopOut: { [weak self] in
                    self?.teleprompterPopOutController.open()
                },
                isTeleprompterPopOutOpen: { [weak self] in
                    self?._teleprompterPopOutController?.isOpen ?? false
                },
                onOpenFullscreenLyrics: { [weak self] in
                    guard let self else { return }
                    let sourceRect = self.notchWindowController?.currentExpandedScreenRect()
                    let sourceScreen = self.notchWindowController?.panel.screen
                    self.fullscreenLyricsController.open(fromScreenRect: sourceRect, onScreen: sourceScreen)
                },
                onOpenPreferences: { [weak self] in
                    self?.openPreferences()
                },
                fixedDisplayID: displayID
            )
            controller.show()
            secondaryNotchControllers[displayID] = controller
        }
    }

    private func tearDownSecondaryDisplayControllers() {
        for (_, controller) in secondaryNotchControllers {
            controller.panel.orderOut(nil)
            controller.tearDown()
        }
        secondaryNotchControllers.removeAll()
    }

    private func updateStatusBarVisibility() {
        if settings.showMenuBarIcon {
            if statusItem == nil {
                setupStatusBarItem()
            }
        } else if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    private func setupStatusBarItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = item.button {
            let image = NSImage(named: "MenuBarIcon")
            image?.isTemplate = true
            image?.size = NSSize(width: 22, height: 16)
            button.image = image
            button.toolTip = "Hello Notch"
        }

        let menu = NSMenu()
        menu.delegate = self
        rebuildStatusMenu(menu)
        item.menu = menu
        self.statusItem = item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuildStatusMenu(menu)
    }

    private func rebuildStatusMenu(_ menu: NSMenu) {
        menu.removeAllItems()

        if updaterController.hasAvailableUpdate, let version = updaterController.availableUpdateVersion {
            let updateItem = NSMenuItem(
                title: "Update Available (v\(version))…",
                action: #selector(installAvailableUpdate),
                keyEquivalent: ""
            )
            updateItem.target = self
            menu.addItem(updateItem)
            menu.addItem(.separator())
        }

        let openItem = NSMenuItem(
            title: "Open Hello Notch",
            action: #selector(openHelloNotch),
            keyEquivalent: ""
        )
        openItem.target = self
        menu.addItem(openItem)

        let preferencesItem = NSMenuItem(
            title: "Preferences...",
            action: #selector(openPreferences),
            keyEquivalent: ","
        )
        preferencesItem.target = self
        menu.addItem(preferencesItem)

        if !updaterController.hasAvailableUpdate {
            let updatesItem = NSMenuItem(
                title: "Check for Updates...",
                action: #selector(checkForUpdates),
                keyEquivalent: ""
            )
            updatesItem.target = self
            menu.addItem(updatesItem)
        }

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Quit Hello Notch",
            action: #selector(quitApp),
            keyEquivalent: ""
        )
        quitItem.target = self
        menu.addItem(quitItem)
    }

    @objc private func openHelloNotch() {
        notchWindowController?.expandAndFocus(holdDuration: 5.0)
    }

    @objc private func checkForUpdates() {
        updaterController.checkForUpdates()
    }

    @objc private func installAvailableUpdate() {
        updaterController.installAvailableUpdate()
    }

    @objc private func openPreferences() {
        notchState.collapse()

        if let window = preferencesWindow {
            if window.isMiniaturized {
                window.deminiaturize(nil)
            }
            window.level = .normal
            if let activeScreen = NSScreen.main ?? NSScreen.screens.first,
               window.screen != activeScreen {
                centerWindowOnActiveScreen(window)
            }
            bringPreferencesWindowToFront(window)
            return
        }

        let view = PreferencesView(
            settings: settings,
            clipboardStore: clipboardStore,
            teleprompterStore: teleprompterStore,
            prayerTimesStore: prayerTimesStore,
            musicStore: musicStore,
            updaterController: updaterController
        )
        let hostingController = NSHostingController(rootView: view)
        let window = NSWindow(contentViewController: hostingController)
        window.title = "Hello Notch Preferences"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.level = .normal
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isReleasedWhenClosed = false
        centerWindowOnActiveScreen(window)

        if let existingObserver = preferencesCloseObserver {
            NotificationCenter.default.removeObserver(existingObserver)
            preferencesCloseObserver = nil
        }
        preferencesCloseObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if let observer = self.preferencesCloseObserver {
                    NotificationCenter.default.removeObserver(observer)
                    self.preferencesCloseObserver = nil
                }
                self.preferencesWindow?.contentViewController = nil
                self.preferencesWindow = nil
            }
        }

        self.preferencesWindow = window
        bringPreferencesWindowToFront(window)
    }

    /// Raises `window` to the top of the standard `.normal` window stack even when invoked
    /// from a `.nonactivatingPanel` click, while keeping `.normal` level so other apps cover it naturally when focused.
    private func bringPreferencesWindowToFront(_ window: NSWindow) {
        window.level = .normal
        NSApp.activate()
        window.orderFrontRegardless()
        window.makeKey()

        DispatchQueue.main.async {
            window.level = .normal
            NSApp.activate()
            window.orderFrontRegardless()
            window.makeKey()
        }
    }

    private func centerWindowOnActiveScreen(_ window: NSWindow) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            window.center()
            return
        }
        let visible = screen.visibleFrame
        let size = window.frame.size
        let origin = NSPoint(
            x: visible.midX - size.width / 2,
            y: visible.midY - size.height / 2
        )
        window.setFrameOrigin(origin)
    }

    @objc private func quitApp() {
        let alert = NSAlert()
        alert.messageText = "Quit Hello Notch?"
        alert.informativeText = "Hello Notch will close and stop monitoring your Shelf, Clipboard, Timers, Hydration reminders, and Prayer Times."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Quit Hello Notch")

        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertSecondButtonReturn {
            Self.requestExplicitQuit()
        }
    }

    // MARK: - DMG Installer Prompt

    /// Detects when the app is launched directly from a disk image (`.dmg`) and presents
    /// a clean installer confirmation. Returns `true` when handling install or cancel exit.
    private func promptInstallIfRunningFromDMG() -> Bool {
        #if DEBUG
        return false
        #else
        let bundleURL = Bundle.main.bundleURL.standardizedFileURL
        guard bundleURL.pathExtension == "app" else { return false }

        let path = bundleURL.path
        let homeAppsPath = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications", isDirectory: true).path
        if path.hasPrefix("/Applications/") || path.hasPrefix(homeAppsPath + "/") {
            return false
        }
        if path.contains("/DerivedData/") || path.hasPrefix("/tmp/") || path.hasPrefix("/private/tmp/") {
            return false
        }

        let isReadOnlyVolume = (try? bundleURL.resourceValues(forKeys: [.volumeIsReadOnlyKey]).volumeIsReadOnly) == true
        let isMountedVolume = path.hasPrefix("/Volumes/")
        guard isReadOnlyVolume || isMountedVolume else { return false }

        let alert = NSAlert()
        alert.messageText = "Ready to install Hello Notch?"
        alert.informativeText = "Hello Notch will be installed and launched automatically. Existing versions will be updated."
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Install")
        alert.addButton(withTitle: "Cancel")

        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            installAndRelaunch(from: bundleURL)
        } else {
            Self.requestExplicitQuit()
        }
        return true
        #endif
    }

    private func installAndRelaunch(from sourceURL: URL) {
        let fm = FileManager.default
        let applicationsURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        let destinationURL = applicationsURL.appendingPathComponent(sourceURL.lastPathComponent)
        let stagingURL = applicationsURL.appendingPathComponent(".\(sourceURL.lastPathComponent).installing-\(UUID().uuidString)")

        do {
            try fm.copyItem(at: sourceURL, to: stagingURL)
            if fm.fileExists(atPath: destinationURL.path) {
                _ = try fm.replaceItemAt(destinationURL, withItemAt: stagingURL)
            } else {
                try fm.moveItem(at: stagingURL, to: destinationURL)
            }

            let config = NSWorkspace.OpenConfiguration()
            config.createsNewApplicationInstance = true
            NSWorkspace.shared.openApplication(at: destinationURL, configuration: config) { _, _ in
                DispatchQueue.main.async {
                    Self.requestExplicitQuit()
                }
            }
        } catch {
            try? fm.removeItem(at: stagingURL)
            let errAlert = NSAlert()
            errAlert.messageText = "Installation Failed"
            errAlert.informativeText = "Hello Notch could not be installed to your Applications folder. Please drag Hello Notch into Applications manually.\n\n\(error.localizedDescription)"
            errAlert.alertStyle = .warning
            errAlert.addButton(withTitle: "OK")
            NSApp.activate(ignoringOtherApps: true)
            errAlert.runModal()
            Self.requestExplicitQuit()
        }
    }
}
