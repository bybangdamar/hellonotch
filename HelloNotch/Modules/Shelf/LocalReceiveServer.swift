import Darwin
import Foundation
import Network

// MARK: - Models & Categorization

nonisolated enum ReceivedFileCategory: String, CaseIterable, Sendable {
    case image
    case document
    case music
    case video
    case other

    var folderName: String { rawValue }

    var displayName: String {
        switch self {
        case .image: return "Image"
        case .document: return "Document"
        case .music: return "Music"
        case .video: return "Video"
        case .other: return "Other"
        }
    }

    static func categorize(filename: String) -> ReceivedFileCategory {
        let ext = (filename as NSString).pathExtension.lowercased()
        switch ext {
        case "jpg", "jpeg", "png", "webp", "heic", "heif", "gif", "svg", "bmp", "tiff", "raw", "dng":
            return .image
        case "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "txt", "md", "csv", "rtf", "pages", "numbers", "key", "epub":
            return .document
        case "mp3", "m4a", "wav", "flac", "aac", "ogg", "aiff", "opus", "wma":
            return .music
        case "mp4", "mov", "mkv", "avi", "webm", "m4v", "3gp", "wmv":
            return .video
        default:
            return .other
        }
    }
}

nonisolated struct ReceivedFileItem: Identifiable, Equatable, Sendable {
    let id: UUID
    let filename: String
    let category: ReceivedFileCategory
    let byteSize: Int64
    let savedURL: URL
    let receivedAt: Date
}

// MARK: - LAN IPv4 Interface Detector

nonisolated enum LocalNetworkInterfaceDetector {
    static func currentLANIPv4Address() -> String? {
        var ifaddrPointer: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddrPointer) == 0, let first = ifaddrPointer else {
            return nil
        }
        defer { freeifaddrs(ifaddrPointer) }

        var candidates: [(priority: Int, name: String, ip: String)] = []
        var cursor: UnsafeMutablePointer<ifaddrs>? = first

        while let entry = cursor?.pointee {
            cursor = entry.ifa_next

            let flags = entry.ifa_flags
            guard (flags & UInt32(IFF_UP)) != 0,
                  (flags & UInt32(IFF_RUNNING)) != 0,
                  (flags & UInt32(IFF_LOOPBACK)) == 0,
                  let addr = entry.ifa_addr,
                  addr.pointee.sa_family == UInt8(AF_INET) else {
                continue
            }

            let name = String(cString: entry.ifa_name)
            if name.hasPrefix("utun")
                || name.hasPrefix("awdl")
                || name.hasPrefix("llw")
                || name.hasPrefix("lo")
                || name.hasPrefix("gif")
                || name.hasPrefix("stf") {
                continue
            }

            var sin = addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee }
            var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            guard inet_ntop(AF_INET, &sin.sin_addr, &buffer, socklen_t(INET_ADDRSTRLEN)) != nil else {
                continue
            }

            let ip = String(cString: buffer)
            if ip.hasPrefix("127.") || ip.hasPrefix("169.254.") || ip == "0.0.0.0" {
                continue
            }

            let priority: Int
            if name == "en0" {
                priority = 0
            } else if name.hasPrefix("en") {
                priority = 1
            } else if name.hasPrefix("bridge") {
                priority = 2
            } else {
                priority = 3
            }

            candidates.append((priority: priority, name: name, ip: ip))
        }

        return candidates.min(by: { lhs, rhs in
            if lhs.priority != rhs.priority {
                return lhs.priority < rhs.priority
            }
            return lhs.name < rhs.name
        })?.ip
    }
}

// MARK: - Storage & Filename Sanitizer

nonisolated enum LocalReceiveFileStorage {
    static var rootDirectoryURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Documents", isDirectory: true)
            .appendingPathComponent("Hello Notch", isDirectory: true)
    }

    static var incomingDirectoryURL: URL {
        rootDirectoryURL.appendingPathComponent(".incoming", isDirectory: true)
    }

    @discardableResult
    static func ensureDirectory(at url: URL) throws -> URL {
        let fm = FileManager.default
        if !fm.fileExists(atPath: url.path) {
            try fm.createDirectory(
                at: url,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
        }
        try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
        return url
    }

    static func ensureRootAndIncomingDirectories() throws -> URL {
        let root = try ensureDirectory(at: rootDirectoryURL)
        _ = root
        return try ensureDirectory(at: incomingDirectoryURL)
    }

    static func createPartFile() throws -> (url: URL, handle: FileHandle) {
        let incoming = try ensureRootAndIncomingDirectories()
        let partURL = incoming.appendingPathComponent("\(UUID().uuidString).part", isDirectory: false)
        let fm = FileManager.default
        fm.createFile(
            atPath: partURL.path,
            contents: nil,
            attributes: [.posixPermissions: 0o600]
        )
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: partURL.path)
        let handle = try FileHandle(forWritingTo: partURL)
        return (partURL, handle)
    }

    static func removeFileQuietly(at url: URL) {
        try? FileManager.default.removeItem(at: url)
    }

    static func cleanupIncomingStagingDirectory() {
        let fm = FileManager.default
        let incoming = incomingDirectoryURL
        guard let contents = try? fm.contentsOfDirectory(
            at: incoming,
            includingPropertiesForKeys: nil,
            options: []
        ) else {
            return
        }
        for url in contents {
            try? fm.removeItem(at: url)
        }
    }

    static func availableDiskBytes(at url: URL) -> Int64? {
        let targetURL: URL
        if FileManager.default.fileExists(atPath: url.path) {
            targetURL = url
        } else {
            targetURL = FileManager.default.homeDirectoryForCurrentUser
        }

        if let values = try? targetURL.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
           let important = values.volumeAvailableCapacityForImportantUsage,
           important > 0 {
            return important
        }
        if let values = try? targetURL.resourceValues(forKeys: [.volumeAvailableCapacityKey]),
           let available = values.volumeAvailableCapacity {
            return Int64(available)
        }
        return nil
    }

    static func sanitizeFilename(_ raw: String) -> String {
        let normalized = raw.replacingOccurrences(of: "\\", with: "/")
        let lastComponent = URL(fileURLWithPath: normalized).lastPathComponent

        var cleanedScalars = String.UnicodeScalarView()
        for scalar in lastComponent.unicodeScalars {
            let v = scalar.value
            // Strip ASCII control characters, DEL, C1 controls
            if v < 0x20 || (v >= 0x7F && v <= 0x9F) {
                continue
            }
            // Strip Unicode BiDi controls/overrides and BOM
            if v == 0x200E || v == 0x200F || (v >= 0x202A && v <= 0x202E) || (v >= 0x2066 && v <= 0x2069) || v == 0xFEFF {
                continue
            }
            // Strip path separators & reserved characters
            if scalar == "/" || scalar == "\\" || scalar == ":" || scalar == "\0" {
                continue
            }
            cleanedScalars.append(scalar)
        }

        var sanitized = String(cleanedScalars)
        // Collapse repeated whitespace
        let parts = sanitized.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }
        sanitized = parts.joined(separator: " ")

        // Strip leading dots and trailing dots/spaces to block `..`, `.dotfiles`, etc.
        while sanitized.hasPrefix(".") || sanitized.hasPrefix(" ") {
            sanitized.removeFirst()
        }
        while sanitized.hasSuffix(".") || sanitized.hasSuffix(" ") {
            sanitized.removeLast()
        }

        let timestamp = fallbackTimestamp()
        if sanitized.isEmpty {
            return "file_\(timestamp)"
        }

        let ns = sanitized as NSString
        var ext = ns.pathExtension
        var stem = ns.deletingPathExtension

        if ext.count > 20 {
            ext = String(ext.prefix(20))
        }
        while stem.hasPrefix(".") || stem.hasPrefix(" ") {
            stem.removeFirst()
        }
        while stem.hasSuffix(".") || stem.hasSuffix(" ") {
            stem.removeLast()
        }

        if stem.isEmpty {
            return ext.isEmpty ? "file_\(timestamp)" : "file_\(timestamp).\(ext)"
        }
        if stem.count > 180 {
            stem = String(stem.prefix(180))
        }

        return ext.isEmpty ? stem : "\(stem).\(ext)"
    }

    static func finalizePartFile(
        at partURL: URL,
        originalFilename: String,
        byteSize: Int64
    ) throws -> ReceivedFileItem {
        let sanitized = sanitizeFilename(originalFilename)
        let category = ReceivedFileCategory.categorize(filename: sanitized)

        _ = try ensureDirectory(at: rootDirectoryURL)
        let categoryDir = try ensureDirectory(at: rootDirectoryURL.appendingPathComponent(category.folderName, isDirectory: true))

        let destURL = uniqueDestinationURL(in: categoryDir, filename: sanitized)
        let fm = FileManager.default
        try fm.moveItem(at: partURL, to: destURL)
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destURL.path)

        return ReceivedFileItem(
            id: UUID(),
            filename: destURL.lastPathComponent,
            category: category,
            byteSize: byteSize,
            savedURL: destURL,
            receivedAt: Date()
        )
    }

    private static func uniqueDestinationURL(in directory: URL, filename: String) -> URL {
        let fm = FileManager.default
        let initial = directory.appendingPathComponent(filename, isDirectory: false)
        if !fm.fileExists(atPath: initial.path) {
            return initial
        }

        let ns = filename as NSString
        let ext = ns.pathExtension
        let stem = ns.deletingPathExtension

        var index = 1
        while index < 10_000 {
            let candidateName = ext.isEmpty ? "\(stem) (\(index))" : "\(stem) (\(index)).\(ext)"
            let candidate = directory.appendingPathComponent(candidateName, isDirectory: false)
            if !fm.fileExists(atPath: candidate.path) {
                return candidate
            }
            index += 1
        }
        let fallbackName = ext.isEmpty ? "\(stem) (\(UUID().uuidString.prefix(8)))" : "\(stem) (\(UUID().uuidString.prefix(8))).\(ext)"
        return directory.appendingPathComponent(fallbackName, isDirectory: false)
    }

    private static func fallbackTimestamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        return formatter.string(from: Date())
    }
}

// MARK: - Self-Contained Mobile Web Uploader

nonisolated enum LocalReceiveWebPage {
    static func html(hostName: String, tokenPath: String, iconDataURI: String?) -> Data {
        let escapedHost = escapeHTML(hostName)
        let escapedPath = escapeJSString(tokenPath)
        let iconHTML: String
        if let iconDataURI, !iconDataURI.isEmpty {
            iconHTML = "<img class=\"app-icon\" src=\"\(iconDataURI)\" alt=\"Hello Notch\" />"
        } else {
            iconHTML = "<svg width=\"24\" height=\"24\" viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"#2563EB\" stroke-width=\"2\" stroke-linecap=\"round\" stroke-linejoin=\"round\"><path d=\"M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4\"></path><polyline points=\"17 8 12 3 7 8\"></polyline><line x1=\"12\" y1=\"3\" x2=\"12\" y2=\"15\"></line></svg>"
        }

        let page = """
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover" />
  <title>Send to Hello Notch</title>
  <style>
    :root {
      color-scheme: light;
      --bg: #F8FAFC;
      --card: #FFFFFF;
      --text: #0F172A;
      --muted: #64748B;
      --subtle: #94A3B8;
      --border: #E5EBF2;
      --accent: #2563EB;
      --accent-hover: #1D4ED8;
      --accent-soft: #EFF6FF;
      --green: #10B981;
      --green-text: #059669;
      --green-soft: #ECFDF5;
      --green-border: #D1FAE5;
      --amber: #D97706;
    }
    * { box-sizing: border-box; -webkit-tap-highlight-color: transparent; }
    html, body {
      margin: 0;
      min-height: 100%;
    }
    body {
      min-height: 100vh;
      background: var(--bg);
      color: var(--text);
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif;
      display: flex;
      justify-content: center;
      padding: 36px 20px 48px;
      transition: background 0.16s ease;
    }
    body.page-dragover {
      background: #F1F6FE;
    }
    .container {
      width: 100%;
      max-width: 560px;
      display: flex;
      flex-direction: column;
      gap: 24px;
    }
    .header {
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 14px;
      padding: 0 4px;
    }
    .header-left {
      display: flex;
      align-items: center;
      gap: 14px;
      min-width: 0;
    }
    .app-icon-wrap {
      width: 48px;
      height: 48px;
      border-radius: 14px;
      background: #FFFFFF;
      box-shadow: 0 2px 10px rgba(15, 23, 42, 0.06), 0 0 0 1px rgba(15, 23, 42, 0.04);
      display: flex;
      align-items: center;
      justify-content: center;
      flex-shrink: 0;
      overflow: hidden;
    }
    .app-icon {
      width: 48px;
      height: 48px;
      object-fit: cover;
      display: block;
    }
    .title {
      font-size: 18px;
      font-weight: 700;
      letter-spacing: -0.02em;
      line-height: 1.2;
      margin: 0 0 2px;
      color: var(--text);
    }
    .subtitle {
      font-size: 13.5px;
      color: var(--muted);
      margin: 0;
      white-space: nowrap;
      overflow: hidden;
      text-overflow: ellipsis;
    }
    .status-pill {
      display: inline-flex;
      align-items: center;
      gap: 7px;
      padding: 6px 13px;
      border-radius: 999px;
      background: var(--green-soft);
      border: 1px solid var(--green-border);
      color: var(--green-text);
      font-size: 12.5px;
      font-weight: 600;
      white-space: nowrap;
      flex-shrink: 0;
    }
    .status-dot {
      width: 7px;
      height: 7px;
      border-radius: 50%;
      background: var(--green);
    }
    .dropzone {
      background: var(--card);
      border: 2px dashed #E2E8F0;
      border-radius: 26px;
      padding: 52px 28px 46px;
      text-align: center;
      cursor: pointer;
      box-shadow: 0 8px 30px rgba(15, 23, 42, 0.04);
      transition: border-color 0.16s ease, background 0.16s ease, transform 0.14s ease, box-shadow 0.16s ease;
    }
    .dropzone.dragover {
      border-color: var(--accent);
      background: var(--accent-soft);
      box-shadow: 0 10px 32px rgba(37, 99, 235, 0.10);
      transform: scale(0.996);
    }
    .drop-icon {
      width: 56px;
      height: 56px;
      margin: 0 auto 24px;
      border-radius: 16px;
      background: var(--accent-soft);
      color: var(--accent);
      display: flex;
      align-items: center;
      justify-content: center;
    }
    .drop-title {
      font-size: 21px;
      font-weight: 700;
      letter-spacing: -0.02em;
      margin: 0 0 10px;
      color: var(--text);
    }
    .drop-sub {
      font-size: 14.5px;
      line-height: 1.5;
      color: var(--muted);
      max-width: 280px;
      margin: 0 auto 28px;
    }
    .primary-btn {
      display: inline-flex;
      align-items: center;
      justify-content: center;
      border: none;
      border-radius: 999px;
      background: var(--accent);
      color: #FFFFFF;
      font-size: 14.5px;
      font-weight: 600;
      padding: 13px 32px;
      cursor: pointer;
      box-shadow: 0 6px 16px rgba(37, 99, 235, 0.24);
      transition: background 0.14s ease, transform 0.12s ease, box-shadow 0.14s ease;
    }
    .primary-btn:hover {
      background: var(--accent-hover);
      box-shadow: 0 8px 20px rgba(37, 99, 235, 0.28);
    }
    .primary-btn:active {
      opacity: 0.92;
      transform: scale(0.98);
    }
    .hint {
      font-size: 12.5px;
      color: var(--subtle);
      text-align: center;
      margin: 22px 0 0;
    }
    .transfers-section {
      display: flex;
      flex-direction: column;
      gap: 12px;
    }
    .transfers-header {
      display: flex;
      align-items: center;
      justify-content: space-between;
      padding: 0 4px;
    }
    .transfers-label {
      font-size: 11.5px;
      font-weight: 700;
      letter-spacing: 0.06em;
      text-transform: uppercase;
      color: var(--muted);
    }
    .clear-btn {
      border: none;
      background: transparent;
      color: var(--muted);
      font-size: 12.5px;
      font-weight: 500;
      padding: 2px 4px;
      cursor: pointer;
      transition: color 0.14s ease;
    }
    .clear-btn:hover {
      color: var(--text);
    }
    .file-list {
      display: flex;
      flex-direction: column;
      gap: 10px;
    }
    .file-item {
      background: var(--card);
      border: 1px solid var(--border);
      border-radius: 16px;
      padding: 14px 16px 13px;
      box-shadow: 0 2px 10px rgba(15, 23, 42, 0.03);
      display: flex;
      flex-direction: column;
      gap: 11px;
    }
    .file-top {
      display: flex;
      align-items: center;
      gap: 13px;
      min-width: 0;
    }
    .file-icon {
      width: 40px;
      height: 40px;
      border-radius: 11px;
      background: #F1F5F9;
      color: #475569;
      display: flex;
      align-items: center;
      justify-content: center;
      flex-shrink: 0;
    }
    .file-info {
      flex: 1;
      min-width: 0;
      display: flex;
      flex-direction: column;
      gap: 3px;
    }
    .file-name {
      font-size: 14.5px;
      font-weight: 600;
      color: var(--text);
      overflow: hidden;
      text-overflow: ellipsis;
      white-space: nowrap;
    }
    .file-meta {
      font-size: 12.5px;
      color: var(--subtle);
      overflow: hidden;
      text-overflow: ellipsis;
      white-space: nowrap;
    }
    .file-badge {
      font-size: 13px;
      font-weight: 600;
      color: var(--accent);
      white-space: nowrap;
      flex-shrink: 0;
      padding-left: 8px;
    }
    .file-badge.sent { color: var(--green-text); }
    .file-badge.error { color: var(--amber); }
    .progress-track {
      height: 4px;
      border-radius: 999px;
      background: #E2E8F0;
      overflow: hidden;
    }
    .progress-fill {
      height: 100%;
      width: 0%;
      border-radius: 999px;
      background: var(--accent);
      transition: width 0.14s linear;
    }
    .progress-fill.sent { background: #22C55E; }
    .progress-fill.error { background: var(--amber); }
    .ended-card {
      background: var(--card);
      border: 1px solid var(--border);
      border-radius: 26px;
      text-align: center;
      padding: 44px 28px;
      box-shadow: 0 8px 30px rgba(15, 23, 42, 0.04);
    }
    .ended-icon {
      width: 52px;
      height: 52px;
      margin: 0 auto 14px;
      border-radius: 16px;
      background: #F1F5F9;
      color: var(--muted);
      display: flex;
      align-items: center;
      justify-content: center;
    }
    .hidden { display: none !important; }
    .footer {
      display: flex;
      align-items: center;
      justify-content: center;
      gap: 7px;
      text-align: center;
      font-size: 12.5px;
      color: var(--subtle);
      margin-top: 2px;
    }
    @media (max-width: 480px) {
      body { padding: 24px 14px 36px; }
      .dropzone { padding: 40px 20px 36px; border-radius: 22px; }
      .drop-title { font-size: 19px; }
    }
  </style>
</head>
<body>
  <main class="container">
    <header class="header">
      <div class="header-left">
        <div class="app-icon-wrap">\(iconHTML)</div>
        <div style="min-width:0;">
          <h1 class="title">Hello Notch</h1>
          <p class="subtitle">\(escapedHost)</p>
        </div>
      </div>
      <div id="statusPill" class="status-pill">
        <span class="status-dot"></span>
        <span>Active</span>
      </div>
    </header>

    <section id="uploadSection">
      <div id="dropzone" class="dropzone" role="button" tabindex="0" aria-label="Choose files to upload">
        <div class="drop-icon">
          <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
            <path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"></path>
            <polyline points="17 8 12 3 7 8"></polyline>
            <line x1="12" y1="3" x2="12" y2="15"></line>
          </svg>
        </div>
        <p class="drop-title">Send files seamlessly</p>
        <p class="drop-sub">Tap below or drag &amp; drop items directly into your Mac.</p>
        <button id="chooseBtn" class="primary-btn" type="button">Choose Files</button>
        <input id="fileInput" type="file" multiple hidden />
        <p class="hint">Up to 1 GB per file &middot; Any format</p>
      </div>
    </section>

    <section id="transfersSection" class="transfers-section hidden">
      <div class="transfers-header">
        <span class="transfers-label">Transfers</span>
        <button id="clearCompletedBtn" class="clear-btn hidden" type="button">Clear completed</button>
      </div>
      <div id="fileList" class="file-list"></div>
    </section>

    <section id="endedSection" class="ended-card hidden">
      <div class="ended-icon">
        <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
          <circle cx="12" cy="12" r="9"></circle>
          <line x1="9" y1="9" x2="15" y2="15"></line>
          <line x1="15" y1="9" x2="9" y2="15"></line>
        </svg>
      </div>
      <h2 class="title" style="font-size:18px;margin-bottom:6px;">Session Ended</h2>
      <p class="subtitle" style="white-space:normal;line-height:1.5;">Start a new session in Hello Notch and scan the new QR code.</p>
    </section>

    <p class="footer">
      <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
        <rect x="3" y="11" width="18" height="11" rx="2" ry="2"></rect>
        <path d="M7 11V7a5 5 0 0 1 10 0v4"></path>
      </svg>
      <span>Local Wi-Fi transfer &middot; Zero cloud upload</span>
    </p>
  </main>

  <script>
    (function () {
      const BASE_PATH = "\(escapedPath)";
      const MAX_CONCURRENT = 2;
      const dropzone = document.getElementById("dropzone");
      const chooseBtn = document.getElementById("chooseBtn");
      const fileInput = document.getElementById("fileInput");
      const fileList = document.getElementById("fileList");
      const uploadSection = document.getElementById("uploadSection");
      const transfersSection = document.getElementById("transfersSection");
      const clearCompletedBtn = document.getElementById("clearCompletedBtn");
      const endedSection = document.getElementById("endedSection");
      const statusPill = document.getElementById("statusPill");

      let sessionEnded = false;
      let activeCount = 0;
      let dragDepth = 0;
      const queue = [];

      function formatBytes(bytes) {
        if (bytes < 1024) return bytes + " B";
        const units = ["KB", "MB", "GB"];
        let v = bytes / 1024;
        let i = 0;
        while (v >= 1024 && i < units.length - 1) { v /= 1024; i++; }
        return v.toFixed(v >= 10 ? 0 : 1) + " " + units[i];
      }

      function syncTransfersVisibility() {
        const items = fileList.querySelectorAll(".file-item");
        if (items.length === 0) {
          transfersSection.classList.add("hidden");
        } else {
          transfersSection.classList.remove("hidden");
        }
        const completed = fileList.querySelectorAll(".file-item.is-done");
        if (completed.length === 0) {
          clearCompletedBtn.classList.add("hidden");
        } else {
          clearCompletedBtn.classList.remove("hidden");
        }
      }

      function markSessionEnded() {
        if (sessionEnded) return;
        sessionEnded = true;
        uploadSection.classList.add("hidden");
        transfersSection.classList.add("hidden");
        endedSection.classList.remove("hidden");
        statusPill.classList.add("hidden");
        document.body.classList.remove("page-dragover");
        dropzone.classList.remove("dragover");
        dragDepth = 0;
        queue.length = 0;
      }

      function checkStatus() {
        if (sessionEnded || document.visibilityState !== "visible") return;
        const xhr = new XMLHttpRequest();
        xhr.open("GET", BASE_PATH + "/status", true);
        xhr.timeout = 5000;
        xhr.onload = function () {
          if (xhr.status !== 200) markSessionEnded();
        };
        xhr.onerror = function () { markSessionEnded(); };
        xhr.ontimeout = function () { markSessionEnded(); };
        xhr.send();
      }

      function enqueueFiles(files) {
        if (sessionEnded || !files || !files.length) return;
        for (let i = 0; i < files.length; i++) {
          const file = files[i];
          const sizeLabel = formatBytes(file.size);
          const item = document.createElement("div");
          item.className = "file-item";

          const top = document.createElement("div");
          top.className = "file-top";

          const iconWrap = document.createElement("div");
          iconWrap.className = "file-icon";
          iconWrap.innerHTML = '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z"></path><polyline points="14 2 14 8 20 8"></polyline></svg>';

          const info = document.createElement("div");
          info.className = "file-info";
          const nameEl = document.createElement("div");
          nameEl.className = "file-name";
          nameEl.textContent = file.name;
          const metaEl = document.createElement("div");
          metaEl.className = "file-meta";
          metaEl.textContent = sizeLabel + " · Waiting";
          info.appendChild(nameEl);
          info.appendChild(metaEl);

          const badgeEl = document.createElement("span");
          badgeEl.className = "file-badge";
          badgeEl.textContent = "Queued";

          top.appendChild(iconWrap);
          top.appendChild(info);
          top.appendChild(badgeEl);

          const track = document.createElement("div");
          track.className = "progress-track";
          const fill = document.createElement("div");
          fill.className = "progress-fill";
          track.appendChild(fill);

          item.appendChild(top);
          item.appendChild(track);
          fileList.prepend(item);

          queue.push({ file, item, sizeLabel, metaEl, badgeEl, fill });
        }
        fileInput.value = "";
        syncTransfersVisibility();
        pumpQueue();
      }

      function pumpQueue() {
        while (!sessionEnded && activeCount < MAX_CONCURRENT && queue.length > 0) {
          const task = queue.shift();
          uploadTask(task);
        }
      }

      function uploadTask(task) {
        activeCount++;
        task.badgeEl.textContent = "Sending";
        task.metaEl.textContent = task.sizeLabel + " · 0%";
        const form = new FormData();
        form.append("file", task.file, task.file.name);

        const xhr = new XMLHttpRequest();
        xhr.open("POST", BASE_PATH + "/upload", true);

        xhr.upload.onprogress = function (e) {
          if (e.lengthComputable) {
            const pct = Math.min(100, Math.round((e.loaded / e.total) * 100));
            task.fill.style.width = pct + "%";
            task.metaEl.textContent = task.sizeLabel + " · " + pct + "%";
          }
        };

        function finishItem() {
          task.item.classList.add("is-done");
          syncTransfersVisibility();
        }

        function done() {
          activeCount = Math.max(0, activeCount - 1);
          pumpQueue();
        }

        xhr.onload = function () {
          if (xhr.status >= 200 && xhr.status < 300) {
            task.fill.style.width = "100%";
            task.fill.classList.add("sent");
            task.badgeEl.classList.add("sent");
            task.badgeEl.textContent = "Sent";
            task.metaEl.textContent = task.sizeLabel + " · Saved on Mac";
            finishItem();
          } else if (xhr.status === 403 || xhr.status === 404) {
            markSessionEnded();
          } else if (xhr.status === 413) {
            task.fill.style.width = "100%";
            task.fill.classList.add("error");
            task.badgeEl.classList.add("error");
            task.badgeEl.textContent = "Too large";
            task.metaEl.textContent = task.sizeLabel + " · Exceeds 1 GB limit";
            finishItem();
          } else if (xhr.status === 507) {
            task.fill.style.width = "100%";
            task.fill.classList.add("error");
            task.badgeEl.classList.add("error");
            task.badgeEl.textContent = "Disk full";
            task.metaEl.textContent = task.sizeLabel + " · Not enough disk space";
            finishItem();
          } else {
            task.fill.style.width = "100%";
            task.fill.classList.add("error");
            task.badgeEl.classList.add("error");
            task.badgeEl.textContent = "Failed";
            task.metaEl.textContent = task.sizeLabel + " · Upload failed";
            finishItem();
          }
          done();
        };

        xhr.onerror = function () {
          if (!xhr.status || xhr.status === 0) {
            markSessionEnded();
          } else {
            task.fill.style.width = "100%";
            task.fill.classList.add("error");
            task.badgeEl.classList.add("error");
            task.badgeEl.textContent = "Failed";
            task.metaEl.textContent = task.sizeLabel + " · Connection lost";
            finishItem();
          }
          done();
        };

        xhr.send(form);
      }

      function hasDraggedFiles(e) {
        if (!e.dataTransfer || !e.dataTransfer.types) return false;
        return Array.prototype.indexOf.call(e.dataTransfer.types, "Files") !== -1;
      }

      function setDragHighlight(active) {
        if (active && !sessionEnded) {
          document.body.classList.add("page-dragover");
          dropzone.classList.add("dragover");
        } else {
          document.body.classList.remove("page-dragover");
          dropzone.classList.remove("dragover");
        }
      }

      chooseBtn.addEventListener("click", function (e) {
        e.stopPropagation();
        fileInput.click();
      });
      dropzone.addEventListener("click", function () { fileInput.click(); });
      dropzone.addEventListener("keydown", function (e) {
        if (e.key === "Enter" || e.key === " ") {
          e.preventDefault();
          fileInput.click();
        }
      });
      fileInput.addEventListener("change", function () { enqueueFiles(fileInput.files); });
      clearCompletedBtn.addEventListener("click", function () {
        const doneItems = fileList.querySelectorAll(".file-item.is-done");
        for (let i = 0; i < doneItems.length; i++) {
          doneItems[i].remove();
        }
        syncTransfersVisibility();
      });

      function resetDragState() {
        dragDepth = 0;
        setDragHighlight(false);
      }

      window.addEventListener("dragenter", function (e) {
        if (!hasDraggedFiles(e)) return;
        e.preventDefault();
        dragDepth++;
        setDragHighlight(true);
      });
      window.addEventListener("dragover", function (e) {
        if (!hasDraggedFiles(e)) return;
        e.preventDefault();
        if (e.dataTransfer) e.dataTransfer.dropEffect = sessionEnded ? "none" : "copy";
        setDragHighlight(true);
      });
      window.addEventListener("dragleave", function (e) {
        if (dragDepth <= 0) return;
        e.preventDefault();
        dragDepth = Math.max(0, dragDepth - 1);
        if (
          dragDepth === 0 ||
          (!e.relatedTarget && (e.clientX <= 0 || e.clientY <= 0 || e.clientX >= window.innerWidth || e.clientY >= window.innerHeight))
        ) {
          resetDragState();
        }
      });
      window.addEventListener("dragend", resetDragState);
      window.addEventListener("blur", resetDragState);
      window.addEventListener("drop", function (e) {
        if (!hasDraggedFiles(e)) return;
        e.preventDefault();
        resetDragState();
        if (e.dataTransfer && e.dataTransfer.files && e.dataTransfer.files.length > 0) {
          enqueueFiles(e.dataTransfer.files);
        }
      });

      document.addEventListener("visibilitychange", checkStatus);
      setInterval(checkStatus, 10000);
    })();
  </script>
</body>
</html>
"""
        return Data(page.utf8)
    }

    private static func escapeHTML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }

    private static func escapeJSString(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "'", with: "\\'")
            .replacingOccurrences(of: "\n", with: "")
            .replacingOccurrences(of: "\r", with: "")
    }
}

// MARK: - Streaming HTTP & Multipart Receive Server

nonisolated final class LocalReceiveServer: @unchecked Sendable {
    static let maxFileBytes: Int64 = 1_073_741_824 // 1 GiB
    static let maxRequestContentLength: Int64 = 1_073_741_824 + 2 * 1024 * 1024
    static let diskSafetyReserveBytes: Int64 = 64 * 1024 * 1024
    static let maxHeaderBytes = 32 * 1024
    static let maxPartHeaderBytes = 16 * 1024
    static let maxConcurrentConnections = 16

    var onReady: (@MainActor @Sendable (UInt16) -> Void)?
    var onFailed: (@MainActor @Sendable (String) -> Void)?
    var onActivity: (@MainActor @Sendable () -> Void)?
    var onUploadCountChanged: (@MainActor @Sendable (Int) -> Void)?
    var onFileReceived: (@MainActor @Sendable (ReceivedFileItem) -> Void)?

    private let lanIP: String
    private let token: String
    private let tokenData: Data
    private let hostName: String
    private let iconDataURI: String?
    private let queue = DispatchQueue(label: "id.hello.notch.dropzone.receive", qos: .userInitiated)

    private var listener: NWListener?
    private var connections: [ObjectIdentifier: ConnectionHandler] = [:]
    private var activeUploads = 0
    private var lastActivityNotifiedAt: Date = .distantPast
    private var isStopped = false

    init(lanIP: String, token: String, hostName: String, iconDataURI: String? = nil) {
        self.lanIP = lanIP
        self.token = token
        self.tokenData = Data(token.utf8)
        self.hostName = hostName
        self.iconDataURI = iconDataURI
    }

    func start() {
        queue.async { [weak self] in
            self?.startOnQueue()
        }
    }

    func stop() {
        queue.async { [weak self] in
            self?.stopOnQueue()
        }
    }

    private func startOnQueue() {
        guard !isStopped else { return }
        LocalReceiveFileStorage.cleanupIncomingStagingDirectory()

        let tcpOptions = NWProtocolTCP.Options()
        tcpOptions.noDelay = true
        tcpOptions.enableKeepalive = true

        let parameters = NWParameters(tls: nil, tcp: tcpOptions)
        parameters.includePeerToPeer = false
        parameters.allowLocalEndpointReuse = true

        let createdListener: NWListener
        do {
            createdListener = try NWListener(using: parameters, on: .any)
        } catch {
            notifyFailed("Unable to start local receive server.")
            return
        }

        self.listener = createdListener

        createdListener.stateUpdateHandler = { [weak self] state in
            guard let self, !self.isStopped else { return }
            switch state {
            case .ready:
                guard let port = createdListener.port?.rawValue, port > 0 else {
                    self.notifyFailed("Unable to bind an available local port.")
                    self.stopOnQueue()
                    return
                }
                let callback = self.onReady
                Task { @MainActor in
                    callback?(port)
                }
            case .failed:
                self.notifyFailed("Local Wi-Fi listener failed. Check your network connection.")
                self.stopOnQueue()
            default:
                break
            }
        }

        createdListener.newConnectionHandler = { [weak self] connection in
            self?.acceptConnection(connection)
        }

        createdListener.start(queue: queue)
    }

    private func stopOnQueue() {
        guard !isStopped else { return }
        isStopped = true

        onReady = nil
        onFailed = nil
        onActivity = nil
        onUploadCountChanged = nil
        onFileReceived = nil

        listener?.stateUpdateHandler = nil
        listener?.newConnectionHandler = nil
        listener?.cancel()
        listener = nil

        let currentConnections = Array(connections.values)
        connections.removeAll()
        for handler in currentConnections {
            handler.cancelAndCleanup()
        }

        activeUploads = 0
        LocalReceiveFileStorage.cleanupIncomingStagingDirectory()
    }

    private func acceptConnection(_ connection: NWConnection) {
        guard !isStopped else {
            connection.cancel()
            return
        }
        guard connections.count < Self.maxConcurrentConnections else {
            connection.cancel()
            return
        }

        let handler = ConnectionHandler(
            connection: connection,
            queue: queue,
            tokenData: tokenData,
            tokenPath: "/s/\(token)",
            hostName: hostName,
            iconDataURI: iconDataURI,
            onActivity: { [weak self] force in
                self?.notifyActivity(force: force)
            },
            onUploadStarted: { [weak self] in
                self?.incrementActiveUploads()
            },
            onUploadEnded: { [weak self] in
                self?.decrementActiveUploads()
            },
            onFileReceived: { [weak self] item in
                self?.notifyFileReceived(item)
            },
            onClosed: { [weak self] id in
                self?.connections.removeValue(forKey: id)
            }
        )

        connections[ObjectIdentifier(handler)] = handler
        handler.start()
    }

    private func incrementActiveUploads() {
        guard !isStopped else { return }
        activeUploads += 1
        let count = activeUploads
        let callback = onUploadCountChanged
        Task { @MainActor in
            callback?(count)
        }
    }

    private func decrementActiveUploads() {
        guard !isStopped else { return }
        activeUploads = max(0, activeUploads - 1)
        let count = activeUploads
        let callback = onUploadCountChanged
        Task { @MainActor in
            callback?(count)
        }
    }

    private func notifyActivity(force: Bool) {
        guard !isStopped else { return }
        let now = Date()
        if !force && now.timeIntervalSince(lastActivityNotifiedAt) < 5.0 {
            return
        }
        lastActivityNotifiedAt = now
        let callback = onActivity
        Task { @MainActor in
            callback?()
        }
    }

    private func notifyFileReceived(_ item: ReceivedFileItem) {
        guard !isStopped else { return }
        let callback = onFileReceived
        Task { @MainActor in
            callback?(item)
        }
    }

    private func notifyFailed(_ message: String) {
        let callback = onFailed
        Task { @MainActor in
            callback?(message)
        }
    }
}

// MARK: - Connection Handler & Streaming Multipart Parser

private nonisolated final class ConnectionHandler: @unchecked Sendable {
    private enum Phase {
        case readingHeaders
        case streamingMultipart(MultipartParser)
        case finished
    }

    private let connection: NWConnection
    private let queue: DispatchQueue
    private let tokenData: Data
    private let tokenPath: String
    private let hostName: String
    private let iconDataURI: String?
    private let onActivity: (Bool) -> Void
    private let onUploadStarted: () -> Void
    private let onUploadEnded: () -> Void
    private let onFileReceived: (ReceivedFileItem) -> Void
    private let onClosed: (ObjectIdentifier) -> Void

    private var phase: Phase = .readingHeaders
    private var headerBuffer = Data()
    private var idleWorkItem: DispatchWorkItem?
    private var isClosed = false
    private var didIncrementUpload = false

    private static let headerTerminator = Data("\r\n\r\n".utf8)

    init(
        connection: NWConnection,
        queue: DispatchQueue,
        tokenData: Data,
        tokenPath: String,
        hostName: String,
        iconDataURI: String?,
        onActivity: @escaping (Bool) -> Void,
        onUploadStarted: @escaping () -> Void,
        onUploadEnded: @escaping () -> Void,
        onFileReceived: @escaping (ReceivedFileItem) -> Void,
        onClosed: @escaping (ObjectIdentifier) -> Void
    ) {
        self.connection = connection
        self.queue = queue
        self.tokenData = tokenData
        self.tokenPath = tokenPath
        self.hostName = hostName
        self.iconDataURI = iconDataURI
        self.onActivity = onActivity
        self.onUploadStarted = onUploadStarted
        self.onUploadEnded = onUploadEnded
        self.onFileReceived = onFileReceived
        self.onClosed = onClosed
    }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .failed, .cancelled:
                self.cleanupAndFinish()
            default:
                break
            }
        }
        connection.start(queue: queue)
        resetIdleTimeout()
        receiveNextChunk()
    }

    func cancelAndCleanup() {
        guard !isClosed else { return }
        cleanupAndFinish()
        connection.cancel()
    }

    private func cleanupAndFinish() {
        guard !isClosed else { return }
        isClosed = true

        idleWorkItem?.cancel()
        idleWorkItem = nil

        if case .streamingMultipart(let parser) = phase {
            parser.abort()
        }
        phase = .finished
        headerBuffer.removeAll(keepingCapacity: false)

        if didIncrementUpload {
            didIncrementUpload = false
            onUploadEnded()
        }

        onClosed(ObjectIdentifier(self))
    }

    private func resetIdleTimeout() {
        idleWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.cancelAndCleanup()
        }
        idleWorkItem = item
        queue.asyncAfter(deadline: .now() + 30.0, execute: item)
    }

    private func receiveNextChunk() {
        guard !isClosed else { return }
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            guard let self, !self.isClosed else { return }

            if let data, !data.isEmpty {
                self.resetIdleTimeout()
                self.handleIncomingData(data)
            }

            if self.isClosed { return }

            if error != nil {
                self.cleanupAndFinish()
                self.connection.cancel()
                return
            }

            if isComplete {
                self.handleStreamEOF()
                return
            }

            self.receiveNextChunk()
        }
    }

    private func handleIncomingData(_ data: Data) {
        switch phase {
        case .readingHeaders:
            headerBuffer.append(data)
            if let range = headerBuffer.range(of: Self.headerTerminator) {
                let headerData = headerBuffer.subdata(in: headerBuffer.startIndex..<range.lowerBound)
                let remainder = Data(headerBuffer[range.upperBound...])
                headerBuffer.removeAll(keepingCapacity: false)
                processHeaders(headerData, initialBody: remainder)
            } else if headerBuffer.count > LocalReceiveServer.maxHeaderBytes {
                sendTextResponse(status: "431 Request Header Fields Too Large", body: "Headers too large")
            }

        case .streamingMultipart(let parser):
            onActivity(false)
            handleMultipartChunk(parser: parser, chunk: data)

        case .finished:
            break
        }
    }

    private func handleStreamEOF() {
        if case .streamingMultipart(let parser) = phase {
            if parser.isFinished {
                sendJSONResponse(status: "200 OK", json: "{\"ok\":true,\"files\":\(parser.receivedCount)}")
            } else {
                sendTextResponse(status: "400 Bad Request", body: "Incomplete upload")
            }
        } else if !isClosed {
            cleanupAndFinish()
            connection.cancel()
        }
    }

    private func processHeaders(_ headerData: Data, initialBody: Data) {
        guard let headerString = String(data: headerData, encoding: .utf8) ?? String(data: headerData, encoding: .isoLatin1) else {
            sendTextResponse(status: "400 Bad Request", body: "Invalid request")
            return
        }

        let lines = headerString.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else {
            sendTextResponse(status: "400 Bad Request", body: "Invalid request")
            return
        }

        let parts = requestLine.split(separator: " ")
        guard parts.count >= 2 else {
            sendTextResponse(status: "400 Bad Request", body: "Invalid request line")
            return
        }

        let method = String(parts[0]).uppercased()
        let rawTarget = String(parts[1])
        let pathOnly = rawTarget.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? rawTarget

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            if let colon = line.firstIndex(of: ":") {
                let key = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
                let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                headers[key] = value
            }
        }

        // Strict path & constant-time token validation
        guard pathOnly.hasPrefix("/s/") else {
            sendTextResponse(status: "404 Not Found", body: "Not Found")
            return
        }

        let afterPrefix = String(pathOnly.dropFirst(3))
        let pathSegments = afterPrefix.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard let candidateToken = pathSegments.first, !candidateToken.isEmpty else {
            sendTextResponse(status: "404 Not Found", body: "Not Found")
            return
        }

        guard constantTimeEquals(Data(candidateToken.utf8), tokenData) else {
            sendTextResponse(status: "403 Forbidden", body: "Forbidden")
            return
        }

        let subPath = pathSegments.dropFirst().joined(separator: "/")

        switch subPath {
        case "":
            guard method == "GET" else {
                sendTextResponse(status: "405 Method Not Allowed", body: "Method Not Allowed")
                return
            }
            onActivity(true)
            let html = LocalReceiveWebPage.html(hostName: hostName, tokenPath: tokenPath, iconDataURI: iconDataURI)
            sendResponse(
                status: "200 OK",
                contentType: "text/html; charset=utf-8",
                body: html,
                extraHeaders: [
                    "Content-Security-Policy": "default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; connect-src 'self'; img-src data:;"
                ]
            )

        case "status":
            guard method == "GET" else {
                sendTextResponse(status: "405 Method Not Allowed", body: "Method Not Allowed")
                return
            }
            let escapedHost = jsonEscape(hostName)
            sendJSONResponse(status: "200 OK", json: "{\"active\":true,\"host\":\"\(escapedHost)\"}")

        case "upload":
            guard method == "POST" else {
                sendTextResponse(status: "405 Method Not Allowed", body: "Method Not Allowed")
                return
            }
            beginMultipartUpload(headers: headers, initialBody: initialBody)

        default:
            sendTextResponse(status: "404 Not Found", body: "Not Found")
        }
    }

    private func beginMultipartUpload(headers: [String: String], initialBody: Data) {
        guard let contentType = headers["content-type"],
              contentType.lowercased().contains("multipart/form-data"),
              let boundary = Self.extractBoundary(from: contentType) else {
            sendTextResponse(status: "400 Bad Request", body: "Expected multipart/form-data")
            return
        }

        guard let lengthString = headers["content-length"],
              let contentLength = Int64(lengthString),
              contentLength >= 0 else {
            sendTextResponse(status: "411 Length Required", body: "Content-Length required")
            return
        }

        if contentLength > LocalReceiveServer.maxRequestContentLength {
            sendTextResponse(status: "413 Payload Too Large", body: "Maximum file size is 1 GB")
            return
        }

        if let freeBytes = LocalReceiveFileStorage.availableDiskBytes(at: LocalReceiveFileStorage.rootDirectoryURL),
           freeBytes < contentLength + LocalReceiveServer.diskSafetyReserveBytes {
            sendTextResponse(status: "507 Insufficient Storage", body: "Not enough free disk space on this Mac")
            return
        }

        didIncrementUpload = true
        onUploadStarted()
        onActivity(true)

        let parser = MultipartParser(
            boundary: boundary,
            expectedContentLength: contentLength,
            onFileReceived: { [weak self] item in
                self?.onFileReceived(item)
            }
        )
        phase = .streamingMultipart(parser)

        if !initialBody.isEmpty {
            handleMultipartChunk(parser: parser, chunk: initialBody)
        }
    }

    private func handleMultipartChunk(parser: MultipartParser, chunk: Data) {
        do {
            try parser.append(chunk)
            if parser.isFinished {
                sendJSONResponse(status: "200 OK", json: "{\"ok\":true,\"files\":\(parser.receivedCount)}")
            }
        } catch MultipartParser.ParserError.fileTooLarge {
            parser.abort()
            sendTextResponse(status: "413 Payload Too Large", body: "Maximum file size is 1 GB")
        } catch MultipartParser.ParserError.insufficientStorage {
            parser.abort()
            sendTextResponse(status: "507 Insufficient Storage", body: "Not enough free disk space on this Mac")
        } catch {
            parser.abort()
            sendTextResponse(status: "400 Bad Request", body: "Upload failed")
        }
    }

    private func sendTextResponse(status: String, body: String) {
        sendResponse(status: status, contentType: "text/plain; charset=utf-8", body: Data(body.utf8))
    }

    private func sendJSONResponse(status: String, json: String) {
        sendResponse(status: status, contentType: "application/json; charset=utf-8", body: Data(json.utf8))
    }

    private func sendResponse(
        status: String,
        contentType: String,
        body: Data,
        extraHeaders: [String: String] = [:]
    ) {
        guard !isClosed else { return }

        var header = "HTTP/1.1 \(status)\r\n"
        header += "Content-Type: \(contentType)\r\n"
        header += "Content-Length: \(body.count)\r\n"
        header += "Cache-Control: no-store\r\n"
        header += "X-Content-Type-Options: nosniff\r\n"
        for (key, value) in extraHeaders {
            header += "\(key): \(value)\r\n"
        }
        header += "Connection: close\r\n\r\n"

        var responseData = Data(header.utf8)
        responseData.append(body)

        phase = .finished
        idleWorkItem?.cancel()
        idleWorkItem = nil

        connection.send(content: responseData, isComplete: true, completion: .contentProcessed { [weak self] _ in
            guard let self else { return }
            self.cleanupAndFinish()
            self.connection.cancel()
        })
    }

    private func constantTimeEquals(_ a: Data, _ b: Data) -> Bool {
        guard a.count == b.count else { return false }
        var diff: UInt8 = 0
        for (lhs, rhs) in zip(a, b) {
            diff |= (lhs ^ rhs)
        }
        return diff == 0
    }

    private func jsonEscape(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
    }

    private static func extractBoundary(from contentType: String) -> String? {
        for rawParam in contentType.split(separator: ";").dropFirst() {
            let param = rawParam.trimmingCharacters(in: .whitespaces)
            if param.lowercased().hasPrefix("boundary=") {
                var value = String(param.dropFirst("boundary=".count))
                if value.hasPrefix("\"") && value.hasSuffix("\"") && value.count >= 2 {
                    value.removeFirst()
                    value.removeLast()
                }
                let trimmed = value.trimmingCharacters(in: .whitespaces)
                return trimmed.isEmpty ? nil : trimmed
            }
        }
        return nil
    }
}

private nonisolated final class MultipartParser {
    enum ParserError: Error {
        case malformed
        case fileTooLarge
        case insufficientStorage
    }

    private enum State {
        case preamble
        case partHeaders
        case partBody
        case afterBoundary
        case finished
    }

    private let firstBoundary: Data
    private let delimiterBoundary: Data
    private let headerTerminator = Data("\r\n\r\n".utf8)
    private let expectedContentLength: Int64
    private let onFileReceived: (ReceivedFileItem) -> Void

    private var state: State = .preamble
    private var buffer = Data()
    private var totalBytesFed: Int64 = 0

    private var currentPartIsFile = false
    private var currentFilename = "file"
    private var currentPartURL: URL?
    private var currentFileHandle: FileHandle?
    private var currentFileBytes: Int64 = 0

    private(set) var receivedCount = 0
    var isFinished: Bool { state == .finished }

    init(
        boundary: String,
        expectedContentLength: Int64,
        onFileReceived: @escaping (ReceivedFileItem) -> Void
    ) {
        self.firstBoundary = Data("--\(boundary)".utf8)
        self.delimiterBoundary = Data("\r\n--\(boundary)".utf8)
        self.expectedContentLength = expectedContentLength
        self.onFileReceived = onFileReceived
    }

    func abort() {
        closeCurrentPartFile(delete: true)
        buffer.removeAll(keepingCapacity: false)
        state = .finished
    }

    func append(_ chunk: Data) throws {
        guard state != .finished else { return }
        totalBytesFed += Int64(chunk.count)
        if totalBytesFed > LocalReceiveServer.maxRequestContentLength {
            throw ParserError.fileTooLarge
        }

        buffer.append(chunk)

        var keepProcessing = true
        while keepProcessing && state != .finished {
            keepProcessing = try processBuffer()
        }

        if state != .finished && totalBytesFed >= expectedContentLength && buffer.isEmpty {
            state = .finished
        }
    }

    private func processBuffer() throws -> Bool {
        switch state {
        case .preamble:
            guard let range = buffer.range(of: firstBoundary) else {
                let keep = firstBoundary.count + 4
                if buffer.count > keep {
                    buffer = Data(buffer.suffix(keep))
                }
                return false
            }
            buffer = Data(buffer[range.upperBound...])
            state = .afterBoundary
            return true

        case .afterBoundary:
            guard buffer.count >= 2 else { return false }
            let prefix = Array(buffer.prefix(2))
            if prefix == [0x2D, 0x2D] { // "--"
                buffer.removeAll(keepingCapacity: false)
                state = .finished
                return false
            }
            if prefix == [0x0D, 0x0A] { // "\r\n"
                buffer = Data(buffer.dropFirst(2))
                state = .partHeaders
                return true
            }
            throw ParserError.malformed

        case .partHeaders:
            guard let range = buffer.range(of: headerTerminator) else {
                if buffer.count > LocalReceiveServer.maxPartHeaderBytes {
                    throw ParserError.malformed
                }
                return false
            }
            let headerData = buffer.subdata(in: buffer.startIndex..<range.lowerBound)
            buffer = Data(buffer[range.upperBound...])
            try beginPart(from: headerData)
            state = .partBody
            return true

        case .partBody:
            if let range = buffer.range(of: delimiterBoundary) {
                let tailData = buffer[buffer.startIndex..<range.lowerBound]
                if !tailData.isEmpty {
                    try writeToCurrentPart(tailData)
                }
                buffer = Data(buffer[range.upperBound...])
                try finalizeCurrentPart()
                state = .afterBoundary
                return true
            }

            let keepTail = delimiterBoundary.count + 4
            guard buffer.count > keepTail else { return false }
            let flushEnd = buffer.index(buffer.endIndex, offsetBy: -keepTail)
            let safeChunk = buffer[buffer.startIndex..<flushEnd]
            try writeToCurrentPart(safeChunk)
            buffer = Data(buffer[flushEnd...])
            return false

        case .finished:
            return false
        }
    }

    private func beginPart(from headerData: Data) throws {
        currentPartIsFile = false
        currentFilename = "file"
        currentFileBytes = 0

        let headerText = String(data: headerData, encoding: .utf8)
            ?? String(data: headerData, encoding: .isoLatin1)
            ?? ""

        for line in headerText.components(separatedBy: "\r\n") {
            let lower = line.lowercased()
            if lower.hasPrefix("content-disposition:") {
                if let extracted = Self.extractFilename(from: line) {
                    currentPartIsFile = true
                    currentFilename = extracted
                    let created = try LocalReceiveFileStorage.createPartFile()
                    currentPartURL = created.url
                    currentFileHandle = created.handle
                }
            }
        }
    }

    private func writeToCurrentPart(_ slice: Data.SubSequence) throws {
        guard currentPartIsFile, let handle = currentFileHandle else { return }
        currentFileBytes += Int64(slice.count)
        if currentFileBytes > LocalReceiveServer.maxFileBytes {
            throw ParserError.fileTooLarge
        }
        do {
            try handle.write(contentsOf: slice)
        } catch let error as NSError {
            if error.code == NSFileWriteOutOfSpaceError || error.code == ENOSPC {
                throw ParserError.insufficientStorage
            }
            throw error
        }
    }

    private func finalizeCurrentPart() throws {
        guard currentPartIsFile, let partURL = currentPartURL else { return }
        let fileSize = currentFileBytes
        let filename = currentFilename
        closeCurrentPartFile(delete: false)

        let item = try LocalReceiveFileStorage.finalizePartFile(
            at: partURL,
            originalFilename: filename,
            byteSize: fileSize
        )
        receivedCount += 1
        onFileReceived(item)
    }

    private func closeCurrentPartFile(delete: Bool) {
        if let handle = currentFileHandle {
            try? handle.close()
            currentFileHandle = nil
        }
        if delete, let partURL = currentPartURL {
            LocalReceiveFileStorage.removeFileQuietly(at: partURL)
        }
        currentPartURL = nil
        currentPartIsFile = false
        currentFileBytes = 0
    }

    private static func extractFilename(from contentDisposition: String) -> String? {
        let params = contentDisposition.split(separator: ";")
        var fallbackFilename: String?

        for rawParam in params.dropFirst() {
            let param = rawParam.trimmingCharacters(in: .whitespaces)
            let lower = param.lowercased()

            if lower.hasPrefix("filename*=") {
                var value = String(param.dropFirst("filename*=".count))
                if value.hasPrefix("\"") && value.hasSuffix("\"") && value.count >= 2 {
                    value.removeFirst()
                    value.removeLast()
                }
                if let quoteIdx = value.range(of: "''") {
                    let encoded = String(value[quoteIdx.upperBound...])
                    if let decoded = encoded.removingPercentEncoding {
                        return decoded
                    }
                }
            } else if lower.hasPrefix("filename=") {
                var value = String(param.dropFirst("filename=".count))
                if value.hasPrefix("\"") && value.hasSuffix("\"") && value.count >= 2 {
                    value.removeFirst()
                    value.removeLast()
                }
                fallbackFilename = value.replacingOccurrences(of: "\\\"", with: "\"")
            }
        }
        return fallbackFilename
    }
}
