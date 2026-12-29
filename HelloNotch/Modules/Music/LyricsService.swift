import CryptoKit
import Foundation

// MARK: - Models

nonisolated struct LyricLine: Identifiable, Codable, Equatable, Sendable {
    let id: Int
    let time: TimeInterval
    let text: String
}

nonisolated enum LyricsPayloadKind: String, Codable, Equatable, Sendable {
    case synced
    case plain
    case instrumental
    case notFound
}

nonisolated struct CachedLyricsEntry: Codable, Equatable, Sendable {
    let cacheKey: String
    let title: String
    let artist: String
    let duration: Int
    let kind: LyricsPayloadKind
    let syncedLines: [LyricLine]
    let plainLines: [String]
    let cachedAt: Date
    var lyricTimeOffset: TimeInterval?
    var lyricSpeedMultiplier: Double?

    static let notFoundTTL: TimeInterval = 3 * 24 * 3600

    init(
        cacheKey: String,
        title: String,
        artist: String,
        duration: Int,
        kind: LyricsPayloadKind,
        syncedLines: [LyricLine],
        plainLines: [String],
        cachedAt: Date,
        lyricTimeOffset: TimeInterval? = nil,
        lyricSpeedMultiplier: Double? = nil
    ) {
        self.cacheKey = cacheKey
        self.title = title
        self.artist = artist
        self.duration = duration
        self.kind = kind
        self.syncedLines = syncedLines
        self.plainLines = plainLines
        self.cachedAt = cachedAt
        self.lyricTimeOffset = lyricTimeOffset
        self.lyricSpeedMultiplier = lyricSpeedMultiplier
    }

    var resolvedOffset: TimeInterval {
        guard let lyricTimeOffset, lyricTimeOffset.isFinite else { return 0.0 }
        return min(10.0, max(-10.0, lyricTimeOffset))
    }

    var resolvedSpeed: Double {
        guard let lyricSpeedMultiplier, lyricSpeedMultiplier.isFinite else { return 1.0 }
        return min(1.25, max(0.75, lyricSpeedMultiplier))
    }

    func isExpired(at now: Date = Date()) -> Bool {
        kind == .notFound && now.timeIntervalSince(cachedAt) >= Self.notFoundTTL
    }

    var asLoadState: LyricsLoadState {
        switch kind {
        case .synced:
            return syncedLines.isEmpty ? .notFound : .synced(syncedLines)
        case .plain:
            return plainLines.isEmpty ? .notFound : .plain(plainLines)
        case .instrumental:
            return .instrumental
        case .notFound:
            return .notFound
        }
    }
}

nonisolated enum LyricsLoadState: Equatable, Sendable {
    case idle
    case loading
    case synced([LyricLine])
    case plain([String])
    case instrumental
    case notFound
}

nonisolated struct LyricsLookupResult: Equatable, Sendable {
    let state: LyricsLoadState
    let offset: TimeInterval
    let speed: Double
}

nonisolated struct LyricsFetchResult: Equatable, Sendable {
    let state: LyricsLoadState
    let offset: TimeInterval
    let speed: Double
    let cacheCount: Int?
}

// MARK: - Sanitizer

nonisolated enum LyricsTextSanitizer {
    static func sanitizeLine(_ raw: String) -> String {
        var scalars = String.UnicodeScalarView()
        scalars.reserveCapacity(raw.unicodeScalars.count)

        for scalar in raw.unicodeScalars {
            let v = scalar.value
            // Strip BiDi override/isolate/direction-mark and BOM characters
            if (0x202A...0x202E).contains(v)
                || (0x2066...0x2069).contains(v)
                || v == 0x200E
                || v == 0x200F
                || v == 0x061C
                || v == 0xFEFF {
                continue
            }
            if scalar == "\t" {
                scalars.append(" ")
                continue
            }
            if CharacterSet.controlCharacters.contains(scalar) {
                continue
            }
            scalars.append(scalar)
        }

        return String(scalars).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func sanitizeBlock(_ raw: String) -> [String] {
        raw.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
            .map(sanitizeLine)
    }
}

// MARK: - Track Metadata Normalizer & Unified Cache Key

nonisolated enum TrackMetadataNormalizer {
    struct QueryCandidate: Equatable, Sendable {
        let artist: String
        let title: String
    }

    struct NormalizedTrack: Equatable, Sendable {
        let cleanedTitle: String
        let cleanedArtist: String
        let exactCandidates: [QueryCandidate]
        let broadSearchQuery: String
        let tokens: [String]
        let cacheKey: String
    }

    private static let noiseKeywords: [String] = [
        "official music video",
        "music video",
        "official video",
        "official audio",
        "official lyric video",
        "official lyrics video",
        "lirik dan terjemahan",
        "lirik lagu",
        "full album",
        "m/v",
        "official",
        "video",
        "mv",
        "audio",
        "lirik",
        "lyrics",
        "lyric",
        "terjemahan",
        "subtitle",
        "sub",
        "karaoke",
        "visualizer",
        "cover",
        "live",
        "acoustic",
        "hd",
        "4k",
        "ost",
        "feat",
        "ft"
    ]

    private static let genericArtists: Set<String> = [
        "",
        "youtube",
        "youtube music",
        "yt music",
        "google chrome",
        "chrome",
        "safari",
        "arc",
        "brave",
        "brave browser",
        "firefox",
        "microsoft edge",
        "edge",
        "vlc",
        "iina",
        "unknown",
        "unknown artist"
    ]

    private static let bracketRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"\([^)]*\)|\[[^\]]*\]|\{[^}]*\}"#,
        options: []
    )

    private static let whitespaceRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"\s+"#,
        options: []
    )

    static func normalize(title rawTitle: String, artist rawArtist: String, duration: TimeInterval) -> NormalizedTrack {
        let sanitizedRawTitle = LyricsTextSanitizer.sanitizeLine(rawTitle)
        let sanitizedRawArtist = LyricsTextSanitizer.sanitizeLine(rawArtist)

        let cleanedArtist = isGenericArtist(sanitizedRawArtist) ? "" : stripNoise(from: sanitizedRawArtist)
        let cleanedTitle = stripNoise(from: sanitizedRawTitle)

        let pair = splitArtistTitlePair(from: cleanedTitle)

        var candidates: [QueryCandidate] = []
        var seenPairs = Set<String>()

        func appendCandidate(artist: String, title: String) {
            let a = artist.trimmingCharacters(in: .whitespacesAndNewlines)
            let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty else { return }
            let dedupe = "\(a.lowercased())|\(t.lowercased())"
            guard seenPairs.insert(dedupe).inserted else { return }
            candidates.append(QueryCandidate(artist: a, title: t))
        }

        // 1. Raw sanitized title (without pipe suffix) + real artist FIRST so MV-specific LRCLIB entries
        //    (e.g. "(Official Music Video)" with a 26s intro) match their true timestamps before generic audio copies.
        let pipeStrippedRawTitle: String
        if let pipeIdx = sanitizedRawTitle.firstIndex(of: "|") {
            pipeStrippedRawTitle = String(sanitizedRawTitle[..<pipeIdx]).trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            pipeStrippedRawTitle = sanitizedRawTitle
        }
        if !cleanedArtist.isEmpty && pipeStrippedRawTitle != cleanedTitle {
            appendCandidate(artist: cleanedArtist, title: pipeStrippedRawTitle)
        }

        // 2. Real artist + cleaned title
        if !cleanedArtist.isEmpty {
            appendCandidate(artist: cleanedArtist, title: cleanedTitle)
        }

        // 3 & 4. Split "PartA - PartB" (handles both Artist - Title and reversed Title - Artist YouTube uploads)
        if let pair {
            appendCandidate(artist: pair.partA, title: pair.partB)
            appendCandidate(artist: pair.partB, title: pair.partA)
        }

        // Broad search query string
        let broadSearchQuery: String
        if let pair {
            broadSearchQuery = "\(pair.partA) \(pair.partB)"
        } else if !cleanedArtist.isEmpty && !cleanedTitle.lowercased().contains(cleanedArtist.lowercased()) {
            broadSearchQuery = "\(cleanedArtist) \(cleanedTitle)"
        } else {
            broadSearchQuery = cleanedTitle
        }

        let tokenSource: String
        if let pair {
            tokenSource = "\(pair.partA) \(pair.partB)"
        } else {
            tokenSource = "\(cleanedArtist) \(cleanedTitle)"
        }
        let tokens = tokenize(tokenSource)

        let bucketedDuration: Int
        if duration.isFinite, duration > 0 {
            bucketedDuration = Int((duration / 5.0).rounded() * 5.0)
        } else {
            bucketedDuration = 0
        }

        let cacheKeyInput = "\(tokens.joined(separator: " "))|\(bucketedDuration)"
        let digest = SHA256.hash(data: Data(cacheKeyInput.utf8))
        let cacheKey = digest.map { String(format: "%02x", $0) }.joined()

        return NormalizedTrack(
            cleanedTitle: cleanedTitle,
            cleanedArtist: cleanedArtist,
            exactCandidates: candidates,
            broadSearchQuery: broadSearchQuery,
            tokens: tokens,
            cacheKey: cacheKey
        )
    }

    static func tokenize(_ input: String) -> [String] {
        let lowered = input.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        var current = ""
        var unique = Set<String>()

        for scalar in lowered.unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) {
                current.unicodeScalars.append(scalar)
            } else if !current.isEmpty {
                unique.insert(current)
                current.removeAll(keepingCapacity: true)
            }
        }
        if !current.isEmpty {
            unique.insert(current)
        }

        return unique.sorted()
    }

    static func stripNoise(from raw: String) -> String {
        var working = raw

        // 1. Strip everything after pipe separator "|"
        if let pipeIdx = working.firstIndex(of: "|") {
            working = String(working[..<pipeIdx])
        }

        // 2. Remove parenthetical/bracketed/braced segments containing noise keywords
        if let bracketRegex {
            let ns = working as NSString
            let matches = bracketRegex.matches(in: working, options: [], range: NSRange(location: 0, length: ns.length))
            var mutable = working
            for match in matches.reversed() {
                let segment = (mutable as NSString).substring(with: match.range)
                if containsNoiseKeyword(segment) {
                    if let swiftRange = Range(match.range, in: mutable) {
                        mutable.removeSubrange(swiftRange)
                    }
                }
            }
            working = mutable
        }

        // 3. Remove trailing standalone tags after hyphen if they match noise keywords
        var changed = true
        while changed {
            changed = false
            for separator in [" - ", " – ", " — "] {
                if let range = working.range(of: separator, options: .backwards) {
                    let tail = String(working[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                    if containsNoiseKeyword(tail) {
                        working = String(working[..<range.lowerBound])
                        changed = true
                        break
                    }
                }
            }
        }

        // 4. Collapse whitespace & trim leading/trailing punctuation
        working = collapseWhitespace(working)
        let trimChars = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "-–—|•:"))
        return working.trimmingCharacters(in: trimChars)
    }

    private static func splitArtistTitlePair(from cleanedTitle: String) -> (partA: String, partB: String)? {
        for separator in [" - ", " – ", " — "] {
            if let range = cleanedTitle.range(of: separator) {
                let partA = cleanedTitle[..<range.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
                let partB = cleanedTitle[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
                if !partA.isEmpty && !partB.isEmpty {
                    return (partA, partB)
                }
            }
        }
        return nil
    }

    private static func isGenericArtist(_ artist: String) -> Bool {
        genericArtists.contains(artist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    private static func containsNoiseKeyword(_ text: String) -> Bool {
        let lower = text.lowercased()
        let cleaned = lower.replacingOccurrences(of: #"[^a-z0-9/ ]+"#, with: " ", options: .regularExpression)
        let padded = " \(collapseWhitespace(cleaned)) "
        for keyword in noiseKeywords {
            if padded.contains(" \(keyword) ") {
                return true
            }
        }
        return false
    }

    private static func collapseWhitespace(_ text: String) -> String {
        guard let whitespaceRegex else { return text.trimmingCharacters(in: .whitespacesAndNewlines) }
        let range = NSRange(location: 0, length: (text as NSString).length)
        return whitespaceRegex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - LRC Parser

nonisolated enum LRCParser {
    private static let timestampRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"\[(\d{1,3}):(\d{2})(?:[\.:](\d{1,3}))?\]"#,
        options: []
    )

    private static let offsetRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"^\[offset\s*:\s*([+-]?\d+)\s*\]$"#,
        options: [.caseInsensitive]
    )

    static func parseSynced(_ rawLRC: String) -> [LyricLine] {
        let lines = rawLRC
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")

        var offsetSeconds: TimeInterval = 0
        if let offsetRegex {
            for line in lines {
                let trimmed = LyricsTextSanitizer.sanitizeLine(line)
                let ns = trimmed as NSString
                let range = NSRange(location: 0, length: ns.length)
                if let match = offsetRegex.firstMatch(in: trimmed, options: [], range: range),
                   match.range(at: 1).location != NSNotFound,
                   let ms = Int(ns.substring(with: match.range(at: 1))) {
                    offsetSeconds = Double(ms) / 1000.0
                    break
                }
            }
        }

        guard let timestampRegex else { return [] }

        var parsed: [(order: Int, time: TimeInterval, text: String)] = []
        var orderCounter = 0

        for rawLine in lines {
            let line = LyricsTextSanitizer.sanitizeLine(rawLine)
            guard !line.isEmpty else { continue }

            let nsLine = line as NSString
            var cursor = 0
            var timestamps: [TimeInterval] = []

            while cursor < nsLine.length {
                let remaining = NSRange(location: cursor, length: nsLine.length - cursor)
                guard let match = timestampRegex.firstMatch(in: line, options: [.anchored], range: remaining) else {
                    break
                }

                let minutesStr = nsLine.substring(with: match.range(at: 1))
                let secondsStr = nsLine.substring(with: match.range(at: 2))
                guard let minutes = Double(minutesStr),
                      let seconds = Double(secondsStr),
                      seconds < 60.0 else {
                    break
                }

                var fractional: TimeInterval = 0
                if match.range(at: 3).location != NSNotFound {
                    let fracStr = nsLine.substring(with: match.range(at: 3))
                    if let fracVal = Double(fracStr) {
                        switch fracStr.count {
                        case 1: fractional = fracVal / 10.0
                        case 2: fractional = fracVal / 100.0
                        default: fractional = fracVal / 1000.0
                        }
                    }
                }

                let totalTime = max(0, minutes * 60.0 + seconds + fractional - offsetSeconds)
                timestamps.append(totalTime)
                cursor = match.range.location + match.range.length

                // Skip spaces immediately between adjacent timestamp tags (e.g. "[01:00.00] [02:00.00]Chorus")
                while cursor < nsLine.length && nsLine.character(at: cursor) == 0x20 {
                    let lookahead = NSRange(location: cursor + 1, length: nsLine.length - cursor - 1)
                    if lookahead.length > 0 && timestampRegex.firstMatch(in: line, options: [.anchored], range: lookahead) != nil {
                        cursor += 1
                    } else {
                        break
                    }
                }
            }

            guard !timestamps.isEmpty else { continue }

            let tail = cursor < nsLine.length ? nsLine.substring(from: cursor) : ""
            let sanitizedText = LyricsTextSanitizer.sanitizeLine(tail)

            for time in timestamps {
                parsed.append((order: orderCounter, time: time, text: sanitizedText))
                orderCounter += 1
            }
        }

        guard !parsed.isEmpty else { return [] }

        parsed.sort { lhs, rhs in
            if abs(lhs.time - rhs.time) > 0.0001 {
                return lhs.time < rhs.time
            }
            return lhs.order < rhs.order
        }

        // Drop leading blank lines before first lyric; collapse consecutive blank breaks after lyrics.
        var normalized: [LyricLine] = []
        var sawContent = false
        var lastWasBlank = false

        for item in parsed {
            let isBlank = item.text.isEmpty
            if isBlank && !sawContent {
                continue
            }
            if isBlank && lastWasBlank {
                continue
            }
            if !isBlank {
                sawContent = true
            }
            lastWasBlank = isBlank
            normalized.append(LyricLine(id: normalized.count, time: item.time, text: item.text))
        }

        // Remove trailing empty break markers
        while normalized.last?.text.isEmpty == true {
            normalized.removeLast()
        }

        return sawContent ? normalized : []
    }

    static func parsePlain(_ rawPlain: String) -> [String] {
        let sanitized = LyricsTextSanitizer.sanitizeBlock(rawPlain)
        var result: [String] = []
        var sawContent = false
        var lastWasBlank = false

        for line in sanitized {
            let isBlank = line.isEmpty
            if isBlank && !sawContent {
                continue
            }
            if isBlank && lastWasBlank {
                continue
            }
            if !isBlank {
                sawContent = true
            }
            lastWasBlank = isBlank
            result.append(line)
        }

        while result.last?.isEmpty == true {
            result.removeLast()
        }

        return sawContent ? result : []
    }

    /// O(log n) binary search returning the active lyric line index at `currentTime`.
    static func activeLineIndex(in lines: [LyricLine], at currentTime: TimeInterval) -> Int? {
        guard !lines.isEmpty else { return nil }
        let t = currentTime + 0.08
        if t < lines[0].time {
            return nil
        }

        var low = 0
        var high = lines.count - 1
        var best = 0

        while low <= high {
            let mid = low + (high - low) / 2
            if lines[mid].time <= t {
                best = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }

        return best
    }
}

// MARK: - Disk Cache (0700 / 0600 POSIX permissions)

actor LyricsDiskCache {
    private let fileManager = FileManager.default
    private let appSupportDirectory: URL
    private let cacheDirectory: URL

    init(customCacheDirectory: URL? = nil) {
        if let customCacheDirectory {
            self.appSupportDirectory = customCacheDirectory.deletingLastPathComponent()
            self.cacheDirectory = customCacheDirectory
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            let appDir = base.appendingPathComponent("Hello Notch", isDirectory: true)
            self.appSupportDirectory = appDir
            self.cacheDirectory = appDir.appendingPathComponent("LyricsCache", isDirectory: true)
        }
    }

    private func fileURL(for key: String) -> URL {
        cacheDirectory.appendingPathComponent("\(key).json", isDirectory: false)
    }

    private func ensureDirectories() {
        let dirAttrs: [FileAttributeKey: Any] = [.posixPermissions: 0o700]
        try? fileManager.createDirectory(at: appSupportDirectory, withIntermediateDirectories: true, attributes: dirAttrs)
        try? fileManager.createDirectory(at: cacheDirectory, withIntermediateDirectories: true, attributes: dirAttrs)
        try? fileManager.setAttributes(dirAttrs, ofItemAtPath: appSupportDirectory.path)
        try? fileManager.setAttributes(dirAttrs, ofItemAtPath: cacheDirectory.path)
    }

    func performStartupMaintenance(limit: Int) -> Int {
        ensureDirectories()
        let files = enumerateCacheFiles()
        for url in files {
            try? fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        }
        return pruneFiles(files, to: limit)
    }

    func read(key: String) -> CachedLyricsEntry? {
        ensureDirectories()
        let url = fileURL(for: key)
        guard fileManager.fileExists(atPath: url.path) else { return nil }

        guard let data = try? Data(contentsOf: url),
              let entry = try? JSONDecoder().decode(CachedLyricsEntry.self, from: data) else {
            try? fileManager.removeItem(at: url)
            return nil
        }

        if entry.isExpired() {
            try? fileManager.removeItem(at: url)
            return nil
        }

        try? fileManager.setAttributes(
            [.modificationDate: Date(), .posixPermissions: 0o600],
            ofItemAtPath: url.path
        )
        return entry
    }

    func write(_ entry: CachedLyricsEntry, limit: Int) -> Int {
        ensureDirectories()
        let url = fileURL(for: entry.cacheKey)
        guard let data = try? JSONEncoder().encode(entry) else {
            return enumerateCacheFiles().count
        }

        do {
            try data.write(to: url, options: [.atomic])
            try? fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch {
            return enumerateCacheFiles().count
        }

        return prune(to: limit)
    }

    func updateAdjustments(key: String, offset: TimeInterval, speed: Double) {
        ensureDirectories()
        let url = fileURL(for: key)
        guard fileManager.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url),
              var entry = try? JSONDecoder().decode(CachedLyricsEntry.self, from: data) else {
            return
        }
        entry.lyricTimeOffset = min(10.0, max(-10.0, offset))
        entry.lyricSpeedMultiplier = min(1.25, max(0.75, speed))
        guard let updated = try? JSONEncoder().encode(entry) else { return }
        try? updated.write(to: url, options: [.atomic])
        try? fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    func removeEntry(key: String) -> Int {
        ensureDirectories()
        let url = fileURL(for: key)
        try? fileManager.removeItem(at: url)
        return enumerateCacheFiles().count
    }

    func prune(to limit: Int) -> Int {
        ensureDirectories()
        return pruneFiles(enumerateCacheFiles(), to: limit)
    }

    func clearAll() -> Int {
        ensureDirectories()
        let files = enumerateCacheFiles()
        for url in files {
            try? fileManager.removeItem(at: url)
        }
        return 0
    }

    private func enumerateCacheFiles() -> [URL] {
        guard let urls = try? fileManager.contentsOfDirectory(
            at: cacheDirectory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        return urls.filter { $0.pathExtension.lowercased() == "json" }
    }

    private func pruneFiles(_ files: [URL], to limit: Int) -> Int {
        let clampedLimit = max(1, limit)
        guard files.count > clampedLimit else { return files.count }

        let sorted = files.sorted { lhs, rhs in
            let lhsDate = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let rhsDate = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return lhsDate < rhsDate
        }

        let removeCount = sorted.count - clampedLimit
        for url in sorted.prefix(removeCount) {
            try? fileManager.removeItem(at: url)
        }

        return clampedLimit
    }
}

// MARK: - LRCLIB Service

nonisolated struct LRCLIBRecord: Decodable, Sendable {
    let id: Int?
    let trackName: String?
    let artistName: String?
    let albumName: String?
    let duration: Double?
    let instrumental: Bool?
    let plainLyrics: String?
    let syncedLyrics: String?
}

nonisolated final class LyricsService: @unchecked Sendable {
    private let session: URLSession
    private let diskCache: LyricsDiskCache
    private let maxResponseBytes = 1_048_576
    private let userAgent = "HelloNotch/1.0 (+https://github.com/bybangdamar/hellonotch)"

    init(diskCache: LyricsDiskCache = LyricsDiskCache()) {
        self.diskCache = diskCache
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8.0
        config.timeoutIntervalForResource = 8.0
        config.waitsForConnectivity = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        self.session = URLSession(configuration: config)
    }

    deinit {
        session.invalidateAndCancel()
    }

    static func makeCacheKey(title: String, artist: String, duration: TimeInterval) -> String {
        TrackMetadataNormalizer.normalize(title: title, artist: artist, duration: duration).cacheKey
    }

    func performStartupMaintenance(limit: Int) async -> Int {
        await diskCache.performStartupMaintenance(limit: limit)
    }

    func pruneCache(to limit: Int) async -> Int {
        await diskCache.prune(to: limit)
    }

    func removeCacheEntry(key: String) async -> Int {
        await diskCache.removeEntry(key: key)
    }

    func clearCache() async -> Int {
        await diskCache.clearAll()
    }

    func updateAdjustments(key: String, offset: TimeInterval, speed: Double) async {
        await diskCache.updateAdjustments(key: key, offset: offset, speed: speed)
    }

    func lookupCache(title: String, artist: String, duration: TimeInterval) async -> LyricsLookupResult? {
        let normalized = TrackMetadataNormalizer.normalize(title: title, artist: artist, duration: duration)
        if let cached = await diskCache.read(key: normalized.cacheKey) {
            return LyricsLookupResult(
                state: cached.asLoadState,
                offset: cached.resolvedOffset,
                speed: cached.resolvedSpeed
            )
        }
        return nil
    }

    func fetchAndCache(
        title: String,
        artist: String,
        duration: TimeInterval,
        cacheLimit: Int
    ) async throws -> LyricsFetchResult {
        let normalized = TrackMetadataNormalizer.normalize(title: title, artist: artist, duration: duration)
        guard !normalized.cleanedTitle.isEmpty else {
            return LyricsFetchResult(state: .notFound, offset: 0.0, speed: 1.0, cacheCount: nil)
        }

        let roundedDuration = duration.isFinite ? max(0, Int(duration.rounded())) : 0
        let cacheKey = normalized.cacheKey

        var fallbackPlainLines: [String]?
        var sawInstrumental = false

        // 1. Exact match (/api/get) across normalized (artist, title) candidates including swapped pairs
        if roundedDuration > 0 {
            for candidate in normalized.exactCandidates where !candidate.artist.isEmpty {
                try Task.checkCancellation()
                if let primary = try await requestExactMatch(
                    title: candidate.title,
                    artist: candidate.artist,
                    duration: roundedDuration
                ) {
                    if primary.instrumental == true {
                        sawInstrumental = true
                        continue
                    }
                    if let syncedRaw = primary.syncedLyrics {
                        let lines = LRCParser.parseSynced(syncedRaw)
                        if !lines.isEmpty {
                            let entry = CachedLyricsEntry(
                                cacheKey: cacheKey,
                                title: normalized.cleanedTitle,
                                artist: candidate.artist,
                                duration: roundedDuration,
                                kind: .synced,
                                syncedLines: lines,
                                plainLines: [],
                                cachedAt: Date()
                            )
                            let count = await diskCache.write(entry, limit: cacheLimit)
                            return LyricsFetchResult(state: .synced(lines), offset: 0.0, speed: 1.0, cacheCount: count)
                        }
                    }
                    if fallbackPlainLines == nil, let plainRaw = primary.plainLyrics {
                        let plain = LRCParser.parsePlain(plainRaw)
                        if !plain.isEmpty {
                            fallbackPlainLines = plain
                        }
                    }
                }
            }
        }

        // 2. Broad search fallback (/api/search?q=...) with scoring
        try Task.checkCancellation()
        let candidates = try await requestSearch(query: normalized.broadSearchQuery)

        if let best = Self.selectBestCandidate(
            from: candidates,
            normalized: normalized,
            rawTitle: title,
            targetDuration: duration
        ) {
            if let syncedRaw = best.syncedLyrics {
                let lines = LRCParser.parseSynced(syncedRaw)
                if !lines.isEmpty {
                    let entry = CachedLyricsEntry(
                        cacheKey: cacheKey,
                        title: normalized.cleanedTitle,
                        artist: normalized.cleanedArtist,
                        duration: roundedDuration,
                        kind: .synced,
                        syncedLines: lines,
                        plainLines: [],
                        cachedAt: Date()
                    )
                    let count = await diskCache.write(entry, limit: cacheLimit)
                    return LyricsFetchResult(state: .synced(lines), offset: 0.0, speed: 1.0, cacheCount: count)
                }
            }
            if best.instrumental == true {
                sawInstrumental = true
            }
            if fallbackPlainLines == nil, let plainRaw = best.plainLyrics {
                let plain = LRCParser.parsePlain(plainRaw)
                if !plain.isEmpty {
                    fallbackPlainLines = plain
                }
            }
        }

        if sawInstrumental {
            let entry = CachedLyricsEntry(
                cacheKey: cacheKey,
                title: normalized.cleanedTitle,
                artist: normalized.cleanedArtist,
                duration: roundedDuration,
                kind: .instrumental,
                syncedLines: [],
                plainLines: [],
                cachedAt: Date()
            )
            let count = await diskCache.write(entry, limit: cacheLimit)
            return LyricsFetchResult(state: .instrumental, offset: 0.0, speed: 1.0, cacheCount: count)
        }

        if let fallbackPlainLines, !fallbackPlainLines.isEmpty {
            let entry = CachedLyricsEntry(
                cacheKey: cacheKey,
                title: normalized.cleanedTitle,
                artist: normalized.cleanedArtist,
                duration: roundedDuration,
                kind: .plain,
                syncedLines: [],
                plainLines: fallbackPlainLines,
                cachedAt: Date()
            )
            let count = await diskCache.write(entry, limit: cacheLimit)
            return LyricsFetchResult(state: .plain(fallbackPlainLines), offset: 0.0, speed: 1.0, cacheCount: count)
        }

        // Authoritative miss across all candidates: persist short-TTL negative cache (3 days)
        let entry = CachedLyricsEntry(
            cacheKey: cacheKey,
            title: normalized.cleanedTitle,
            artist: normalized.cleanedArtist,
            duration: roundedDuration,
            kind: .notFound,
            syncedLines: [],
            plainLines: [],
            cachedAt: Date()
        )
        let count = await diskCache.write(entry, limit: cacheLimit)
        return LyricsFetchResult(state: .notFound, offset: 0.0, speed: 1.0, cacheCount: count)
    }

    /// Scores `/api/search` candidates by:
    /// 1. Presence of `syncedLyrics` (strongly preferred over `plainLyrics`)
    /// 2. Duration proximity (<= 8s ideal; up to 15s when token overlap is strong; > 15s rejected)
    /// 3. Case-insensitive token overlap with normalized query tokens
    /// 4. MV-tag alignment (prefers MV-specific synced lyrics when playing title indicates a music video)
    static func selectBestCandidate(
        from candidates: [LRCLIBRecord],
        normalized: TrackMetadataNormalizer.NormalizedTrack,
        rawTitle: String = "",
        targetDuration: TimeInterval
    ) -> LRCLIBRecord? {
        let queryTokens = Set(normalized.tokens)
        let hasDuration = targetDuration.isFinite && targetDuration > 0
        let rawLower = rawTitle.lowercased()
        let queryIsMV = rawLower.contains("music video") || rawLower.contains("official video") || rawLower.contains("m/v") || rawLower.contains("(mv)") || rawLower.contains("[mv]")

        var bestRecord: LRCLIBRecord?
        var bestScore = Int.min

        for candidate in candidates {
            let candText = "\(candidate.trackName ?? "") \(candidate.artistName ?? "")"
            let candTokens = Set(TrackMetadataNormalizer.tokenize(candText))
            let overlap = queryTokens.isEmpty ? 0 : queryTokens.intersection(candTokens).count

            if !queryTokens.isEmpty && overlap == 0 {
                continue
            }

            let overlapRatio = queryTokens.isEmpty ? 1.0 : Double(overlap) / Double(queryTokens.count)

            var score = overlap * 40

            let candLower = (candidate.trackName ?? "").lowercased()
            let candIsMV = candLower.contains("music video") || candLower.contains("official video") || candLower.contains("m/v") || candLower.contains("(mv)") || candLower.contains("[mv]")
            if queryIsMV && candIsMV {
                score += 200
            } else if !queryIsMV && candIsMV {
                score -= 80
            }

            if hasDuration {
                guard let candDuration = candidate.duration, candDuration.isFinite, candDuration > 0 else {
                    continue
                }
                let diff = abs(candDuration - targetDuration)
                if diff <= 8.0 {
                    score += 300
                } else if diff <= 15.0 && overlapRatio >= 0.6 {
                    score += 150
                } else {
                    continue
                }
            }

            let hasSynced = !(candidate.syncedLyrics?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
            let hasPlain = !(candidate.plainLyrics?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)

            if hasSynced {
                score += 1000
            } else if hasPlain {
                score += 100
            } else if candidate.instrumental == true {
                score += 50
            } else {
                continue
            }

            if score > bestScore {
                bestScore = score
                bestRecord = candidate
            }
        }

        return bestRecord
    }

    // MARK: - HTTP Helpers

    private func requestExactMatch(title: String, artist: String, duration: Int) async throws -> LRCLIBRecord? {
        var components = URLComponents(string: "https://lrclib.net/api/get")
        components?.queryItems = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist),
            URLQueryItem(name: "duration", value: "\(duration)")
        ]
        guard let url = components?.url else { return nil }

        let (data, status) = try await performGET(url: url)
        if status == 404 {
            return nil
        }
        guard status == 200 else {
            throw URLError(.badServerResponse)
        }
        return try? JSONDecoder().decode(LRCLIBRecord.self, from: data)
    }

    private func requestSearch(query: String) async throws -> [LRCLIBRecord] {
        var components = URLComponents(string: "https://lrclib.net/api/search")
        components?.queryItems = [
            URLQueryItem(name: "q", value: query)
        ]
        guard let url = components?.url else { return [] }

        let (data, status) = try await performGET(url: url)
        if status == 404 {
            return []
        }
        guard status == 200 else {
            throw URLError(.badServerResponse)
        }
        return (try? JSONDecoder().decode([LRCLIBRecord].self, from: data)) ?? []
    }

    private func performGET(url: URL) async throws -> (Data, Int) {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 8.0
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request)
        guard data.count <= maxResponseBytes,
              let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        return (data, http.statusCode)
    }
}
