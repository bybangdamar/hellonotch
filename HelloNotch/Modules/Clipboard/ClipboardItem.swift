import Foundation

nonisolated struct ClipboardItem: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    let category: ClipboardItemCategory
    let textContent: String
    let imageFileName: String?
    let textFileName: String?
    let contentHash: String?
    let filePaths: [String]
    let createdAt: Date
    var isPinned: Bool

    init(
        id: UUID = UUID(),
        category: ClipboardItemCategory,
        textContent: String = "",
        imageFileName: String? = nil,
        textFileName: String? = nil,
        contentHash: String? = nil,
        filePaths: [String] = [],
        createdAt: Date = Date(),
        isPinned: Bool = false
    ) {
        self.id = id
        self.category = category
        self.textContent = textContent
        self.imageFileName = imageFileName
        self.textFileName = textFileName
        self.contentHash = contentHash
        self.filePaths = filePaths
        self.createdAt = createdAt
        self.isPinned = isPinned
    }

    var displayText: String {
        switch category {
        case .text, .link:
            let trimmed = textContent.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.replacingOccurrences(of: "\n", with: " ")
        case .image:
            return textContent.isEmpty ? "Image" : textContent
        case .doc:
            if filePaths.count == 1 {
                return URL(fileURLWithPath: filePaths[0]).lastPathComponent
            }
            return "\(filePaths.count) files"
        }
    }

    var secondaryText: String {
        switch category {
        case .link:
            if let host = URL(string: textContent.trimmingCharacters(in: .whitespacesAndNewlines))?.host {
                return host
            }
            return "Link"
        case .doc:
            if let first = filePaths.first {
                return URL(fileURLWithPath: first).deletingLastPathComponent().lastPathComponent
            }
            return "Document"
        case .image:
            return "Image"
        case .text:
            return "Text"
        }
    }
}
