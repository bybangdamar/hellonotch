import AppKit
import Foundation
import SwiftUI

extension Notification.Name {
    static let notchZoneMenuBarVisibilityChanged = Notification.Name("notchZoneMenuBarVisibilityChanged")
    static let notchMenuOrderPreviewChanged = Notification.Name("notchMenuOrderPreviewChanged")
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private static var allowExplicitQuit = false

    static func requestExplicitQuit() {
        allowExplicitQuit = true
        NSApp.terminate(nil)
    }

    static func prepareForSparkleRelaunch() {
        allowExplicitQuit = true
    }

    let settings = AppSettings.shared
    let notchState = NotchState()
    let mirrorCameraManager = MirrorCameraManager()

    private(set) lazy var shelfStore = ShelfStore(settings: settings)
    private(set) lazy var clipboardStore = ClipboardStore(settings: settings)
    private(set) lazy var timersStore = TimersStore(settings: settings)
    private(set) lazy var hydrationStore = HydrationStore(settings: settings)
    private(set) lazy var teleprompterStore = TeleprompterStore(settings: settings)
    private(set) lazy var prayerTimesStore = PrayerTimesStore(settings: settings)
    private(set) lazy var batteryManager = BatteryManager(settings: settings)
    private(set) lazy var caffeineManager = CaffeineManager(settings: settings)
    private(set) lazy var updaterController = UpdaterController()
    private(set) lazy var mirrorPopOutController = MirrorPopOutWindowController(
        cameraManager: mirrorCameraManager,
        settings: settings
    )
    private(set) lazy var teleprompterPopOutController = TeleprompterPopOutWindowController(
        store: teleprompterStore,
        settings: settings
    )

    private var notchWindowController: NotchWindowController?
    private var statusItem: NSStatusItem?
    private var preferencesWindow: NSWindow?
    private var preferencesCloseObserver: NSObjectProtocol?
    private var menuBarObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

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
            clipboardStore: clipboardStore,
            timersStore: timersStore,
            mirrorCameraManager: mirrorCameraManager,
            hydrationStore: hydrationStore,
            teleprompterStore: teleprompterStore,
            prayerTimesStore: prayerTimesStore,
            batteryManager: batteryManager,
            caffeineManager: caffeineManager,
            onOpenMirrorPopOut: { [weak self] in
                self?.mirrorPopOutController.open()
            },
            onCloseMirrorPopOut: { [weak self] in
                self?.mirrorPopOutController.close()
            },
            onOpenTeleprompterPopOut: { [weak self] in
                self?.teleprompterPopOutController.open()
            },
            isTeleprompterPopOutOpen: { [weak self] in
                self?.teleprompterPopOutController.isOpen ?? false
            },
            onOpenPreferences: { [weak self] in
                self?.openPreferences()
            }
        )
        self.notchWindowController = controller
        notchState.playHelloIntro()
        controller.show()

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
        mirrorCameraManager.forceStop()
        shelfStore.performQuitCleanup()
        clipboardStore.performQuitCleanup()
        clipboardStore.stopMonitoring()
        timersStore.stopTimer()
        hydrationStore.stopMonitoring()
        teleprompterStore.stopAll()
        prayerTimesStore.stopMonitoring()
        batteryManager.stopMonitoring()
        caffeineManager.deactivate()
        notchWindowController?.tearDown()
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

        let updatesItem = NSMenuItem(
            title: "Check for Updates...",
            action: #selector(checkForUpdates),
            keyEquivalent: ""
        )
        updatesItem.target = self
        menu.addItem(updatesItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Quit Hello Notch",
            action: #selector(quitApp),
            keyEquivalent: ""
        )
        quitItem.target = self
        menu.addItem(quitItem)

        item.menu = menu
        self.statusItem = item
    }

    @objc private func openHelloNotch() {
        notchWindowController?.expandAndFocus()
    }

    @objc private func checkForUpdates() {
        updaterController.checkForUpdates()
    }

    @objc private func openPreferences() {
        notchState.collapse()

        if let window = preferencesWindow {
            window.level = .normal
            centerWindowOnActiveScreen(window)
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }

        let view = PreferencesView(
            settings: settings,
            clipboardStore: clipboardStore,
            teleprompterStore: teleprompterStore,
            prayerTimesStore: prayerTimesStore,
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
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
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
}
