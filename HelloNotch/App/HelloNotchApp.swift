import SwiftUI

@main
struct HelloNotchApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            PreferencesView(
                settings: appDelegate.settings,
                clipboardStore: appDelegate.clipboardStore,
                teleprompterStore: appDelegate.teleprompterStore,
                prayerTimesStore: appDelegate.prayerTimesStore,
                musicStore: appDelegate.musicStore,
                updaterController: appDelegate.updaterController
            )
        }
    }
}
