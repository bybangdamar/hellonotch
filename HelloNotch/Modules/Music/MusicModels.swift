import AppKit
import Foundation

nonisolated enum MediaAdapterStatus: String, Equatable, Sendable {
    case idle
    case checking
    case ready
    case unavailable
}

nonisolated struct NowPlayingTrack: Equatable, Sendable {
    let title: String
    let artist: String
    let album: String
    let bundleIdentifier: String?
    let duration: TimeInterval
    let elapsedTime: TimeInterval
    let timestamp: Date
    let playbackRate: Double
    let isPlaying: Bool
    let artworkData: Data?

    var trackIdentity: String {
        "\(bundleIdentifier ?? "")|\(title)|\(artist)|\(album)"
    }

    func interpolatedElapsedTime(at now: Date = Date()) -> TimeInterval {
        let effectiveRate = isPlaying ? (playbackRate > 0 ? playbackRate : 1.0) : 0.0
        let raw = elapsedTime + (isPlaying ? max(0, now.timeIntervalSince(timestamp)) * effectiveRate : 0.0)
        if duration > 0 {
            return min(duration, max(0, raw))
        }
        return max(0, raw)
    }

    var subtitleText: String {
        let trimmedArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedAlbum = album.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedArtist.isEmpty && !trimmedAlbum.isEmpty {
            if trimmedArtist.caseInsensitiveCompare(trimmedAlbum) == .orderedSame {
                return trimmedArtist
            }
            return "\(trimmedArtist) — \(trimmedAlbum)"
        }
        if !trimmedArtist.isEmpty {
            return trimmedArtist
        }
        return trimmedAlbum
    }

    static func formatTimestamp(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite else { return "00:00" }
        let total = max(0, Int(seconds.rounded(.down)))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }
}

struct ResolvedMediaSourceApp {
    let bundleIdentifier: String
    let displayName: String
    let icon: NSImage?
    let fallbackSymbol: String
}

final class MediaSourceAppResolver {
    static let shared = MediaSourceAppResolver()

    private static let friendlyNames: [String: String] = [
        "com.spotify.client": "Spotify",
        "com.apple.Music": "Apple Music",
        "com.apple.iTunes": "Apple Music",
        "com.google.Chrome": "Chrome",
        "com.apple.Safari": "Safari",
        "com.apple.WebKit.WebContent": "Safari",
        "company.thebrowser.Browser": "Arc",
        "org.videolan.vlc": "VLC",
        "com.colliderli.iina": "IINA",
        "com.brave.Browser": "Brave",
        "org.mozilla.firefox": "Firefox",
        "com.microsoft.edgemac": "Edge",
        "com.tidal.desktop": "TIDAL",
        "com.apple.podcasts": "Podcasts"
    ]

    private static let browserBundleIDs: Set<String> = [
        "com.google.Chrome",
        "com.apple.Safari",
        "com.apple.WebKit.WebContent",
        "company.thebrowser.Browser",
        "com.brave.Browser",
        "org.mozilla.firefox",
        "com.microsoft.edgemac"
    ]

    private var cache: [String: ResolvedMediaSourceApp] = [:]

    private init() {}

    func resolve(for rawBundleID: String?) -> ResolvedMediaSourceApp? {
        guard let rawBundleID, !rawBundleID.isEmpty else { return nil }
        if let cached = cache[rawBundleID] {
            return cached
        }

        let lookupID = (rawBundleID == "com.apple.WebKit.WebContent") ? "com.apple.Safari" : rawBundleID
        let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: lookupID)

        let displayName: String
        if let friendly = Self.friendlyNames[rawBundleID] ?? Self.friendlyNames[lookupID] {
            displayName = friendly
        } else if let appURL {
            let name = FileManager.default.displayName(atPath: appURL.path)
            displayName = name.hasSuffix(".app") ? String(name.dropLast(4)) : name
        } else {
            displayName = lookupID.split(separator: ".").last.map(String.init) ?? "Media"
        }

        let icon: NSImage?
        if let appURL {
            let loaded = NSWorkspace.shared.icon(forFile: appURL.path)
            loaded.size = NSSize(width: 28, height: 28)
            icon = loaded
        } else {
            icon = nil
        }

        let fallbackSymbol = Self.browserBundleIDs.contains(lookupID) ? "globe" : "music.note"
        let resolved = ResolvedMediaSourceApp(
            bundleIdentifier: rawBundleID,
            displayName: displayName,
            icon: icon,
            fallbackSymbol: fallbackSymbol
        )
        cache[rawBundleID] = resolved
        return resolved
    }
}
