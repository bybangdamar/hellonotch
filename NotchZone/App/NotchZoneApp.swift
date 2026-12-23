import SwiftUI

@main
struct NotchZoneApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            PreferencesView(
                settings: appDelegate.settings,
                clipboardStore: appDelegate.clipboardStore,
                teleprompterStore: appDelegate.teleprompterStore,
                prayerTimesStore: appDelegate.prayerTimesStore,
                updaterController: appDelegate.updaterController
            )
        }
    }
}
