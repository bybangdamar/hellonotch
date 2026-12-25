import AppKit
import Foundation

/// Lightweight reference to a staged file URL held strictly in RAM.
/// NotchZone never duplicates or reads file contents when staging items.
struct ShelfItem: Identifiable, Hashable {
    let id: UUID
    let url: URL
    let addedAt: Date

    init(id: UUID = UUID(), url: URL, addedAt: Date = Date()) {
        self.id = id
        self.url = url.standardizedFileURL
        self.addedAt = addedAt
    }

    var fileName: String {
        url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent
    }

    var filePath: String {
        url.path
    }

    var exists: Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    func icon() -> NSImage {
        NSWorkspace.shared.icon(forFile: url.path)
    }
}
