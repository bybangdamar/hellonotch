import AppKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Lightweight reference to a staged file URL held strictly in RAM.
/// Hello Notch never duplicates or reads file contents when staging items.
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

    var isImage: Bool {
        guard !url.pathExtension.isEmpty,
              let type = UTType(filenameExtension: url.pathExtension) else {
            return false
        }
        return type.conforms(to: .image)
    }

    func icon() -> NSImage {
        NSWorkspace.shared.icon(forFile: url.path)
    }

    /// Generates a lightweight, orientation-corrected thumbnail using ImageIO without decoding the full bitmap.
    nonisolated static func loadThumbnail(for url: URL, maxPixelSize: CGFloat = 160) -> NSImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }
}
