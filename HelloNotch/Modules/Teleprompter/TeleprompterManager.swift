import Combine
import Foundation

struct TeleprompterScript: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    var title: String
    var content: String
    var isPinned: Bool
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        title: String = "",
        content: String,
        isPinned: Bool = false,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = Self.normalizedTitle(title, content: content)
        self.content = content
        self.isPinned = isPinned
        self.updatedAt = updatedAt
    }

    var displayTitle: String {
        Self.normalizedTitle(title, content: content)
    }

    var previewLine: String {
        content
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func normalizedTitle(_ rawTitle: String, content: String) -> String {
        let trimmedTitle = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedTitle.isEmpty {
            return trimmedTitle
        }
        let collapsed = content
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if collapsed.isEmpty {
            return "Untitled Script"
        }
        if collapsed.count <= 30 {
            return collapsed
        }
        return String(collapsed.prefix(30)) + "…"
    }
}

final class TeleprompterManager: ObservableObject {
    @Published private(set) var scripts: [TeleprompterScript] = []
    private(set) var isLoaded: Bool = false

    private let fileManager = FileManager.default

    private var appSupportDirectory: URL {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return base.appendingPathComponent("Hello Notch", isDirectory: true)
    }

    private var scriptsURL: URL {
        appSupportDirectory.appendingPathComponent("teleprompter_scripts.json")
    }

    private var legacyScriptURL: URL {
        appSupportDirectory.appendingPathComponent("teleprompter_script.txt")
    }

    var unpinnedCount: Int {
        scripts.filter { !$0.isPinned }.count
    }

    var pinnedCount: Int {
        scripts.filter(\.isPinned).count
    }

    init() {
        // Lazy-loaded on demand when a Teleprompter surface opens.
    }

    func unloadFromMemory() {
        isLoaded = false
        if !scripts.isEmpty {
            scripts = []
        }
    }

    func reloadIfNeeded() {
        guard !isLoaded else { return }
        loadScripts()
    }

    @discardableResult
    func addScript(title: String, content: String) -> TeleprompterScript {
        reloadIfNeeded()
        let script = TeleprompterScript(
            title: title,
            content: content,
            isPinned: false,
            updatedAt: Date()
        )
        scripts.append(script)
        sortScripts()
        saveScripts()
        return script
    }

    func updateScript(_ script: TeleprompterScript, title: String, content: String) {
        reloadIfNeeded()
        guard let idx = scripts.firstIndex(where: { $0.id == script.id }) else { return }
        scripts[idx].title = TeleprompterScript.normalizedTitle(title, content: content)
        scripts[idx].content = content
        scripts[idx].updatedAt = Date()
        sortScripts()
        saveScripts()
    }

    func deleteScript(_ script: TeleprompterScript) {
        reloadIfNeeded()
        scripts.removeAll { $0.id == script.id }
        saveScripts()
    }

    func togglePin(_ script: TeleprompterScript) {
        reloadIfNeeded()
        guard let idx = scripts.firstIndex(where: { $0.id == script.id }) else { return }
        scripts[idx].isPinned.toggle()
        sortScripts()
        saveScripts()
    }

    func clearUnpinned() {
        reloadIfNeeded()
        scripts.removeAll { !$0.isPinned }
        saveScripts()
    }

    private func sortScripts() {
        scripts.sort { lhs, rhs in
            if lhs.isPinned != rhs.isPinned {
                return lhs.isPinned && !rhs.isPinned
            }
            return lhs.updatedAt > rhs.updatedAt
        }
    }

    private func loadScripts() {
        isLoaded = true
        let dirAttrs: [FileAttributeKey: Any] = [.posixPermissions: 0o700]
        if fileManager.fileExists(atPath: appSupportDirectory.path) {
            try? fileManager.setAttributes(dirAttrs, ofItemAtPath: appSupportDirectory.path)
        }
        if fileManager.fileExists(atPath: scriptsURL.path) {
            try? fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: scriptsURL.path)
            if let data = try? Data(contentsOf: scriptsURL),
               let decoded = try? JSONDecoder().decode([TeleprompterScript].self, from: data) {
                scripts = decoded
                sortScripts()
                return
            }
        }

        // One-time migration from legacy single-script file
        if fileManager.fileExists(atPath: legacyScriptURL.path),
           let content = try? String(contentsOf: legacyScriptURL, encoding: .utf8),
           !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let migrated = TeleprompterScript(title: "", content: content, isPinned: false, updatedAt: Date())
            scripts = [migrated]
            saveScripts()
        }
    }

    private func saveScripts() {
        do {
            let dirAttrs: [FileAttributeKey: Any] = [.posixPermissions: 0o700]
            try fileManager.createDirectory(at: appSupportDirectory, withIntermediateDirectories: true, attributes: dirAttrs)
            try? fileManager.setAttributes(dirAttrs, ofItemAtPath: appSupportDirectory.path)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted]
            let data = try encoder.encode(scripts)
            try data.write(to: scriptsURL, options: .atomic)
            try? fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: scriptsURL.path)
        } catch {
            // Non-fatal persistence error
        }
    }
}
