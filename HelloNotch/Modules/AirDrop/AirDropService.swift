import AppKit
import Foundation

enum AirDropService {
    @discardableResult
    static func send(urls: [URL]) -> Bool {
        let fileURLs = urls.filter(\.isFileURL)
        guard !fileURLs.isEmpty else { return false }
        guard let service = NSSharingService(named: .sendViaAirDrop) else {
            return false
        }
        guard service.canPerform(withItems: fileURLs) else {
            return false
        }
        service.perform(withItems: fileURLs)
        return true
    }

    static func chooseFilesAndSend(
        onWillPresent: () -> Void,
        onDidFinish: (_ count: Int, _ launched: Bool) -> Void
    ) {
        onWillPresent()

        let panel = NSOpenPanel()
        panel.title = "Send via AirDrop"
        panel.prompt = "Send"
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = AppSettings.shared.airDropAllowFolders
        panel.canChooseFiles = true
        panel.resolvesAliases = true

        NSApp.activate(ignoringOtherApps: true)
        let response = panel.runModal()

        guard response == .OK, !panel.urls.isEmpty else {
            onDidFinish(0, false)
            return
        }

        let launched = send(urls: panel.urls)
        onDidFinish(panel.urls.count, launched)
    }
}
