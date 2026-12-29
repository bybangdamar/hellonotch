import Foundation

private nonisolated struct ITunesSearchResponse: Decodable, Sendable {
    let results: [ITunesTrackResult]
}

private nonisolated struct ITunesTrackResult: Decodable, Sendable {
    let trackName: String?
    let artistName: String?
    let trackTimeMillis: Double?
    let artworkUrl100: String?
}

/// Ephemeral, memory-cached HD artwork fallback (600x600 via iTunes Search API)
/// used strictly when opted in and the active media player sends low-resolution (< 400px) or missing artwork.
nonisolated final class MusicArtworkFetcher: @unchecked Sendable {
    private let session: URLSession
    private let memoryCache = NSCache<NSString, ProcessedArtworkBox>()
    private let maxSearchBytes = 256 * 1024
    private let maxImageBytes = 2 * 1024 * 1024
    private let userAgent = "HelloNotch/1.0 (+https://github.com/bybangdamar/hellonotch)"

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 6.0
        config.timeoutIntervalForResource = 6.0
        config.waitsForConnectivity = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        self.session = URLSession(configuration: config)
        self.memoryCache.countLimit = 12
        self.memoryCache.totalCostLimit = 6 * 1024 * 1024
    }

    deinit {
        session.invalidateAndCancel()
    }

    func clearCache() {
        memoryCache.removeAllObjects()
    }

    func fetchHDArtwork(
        title: String,
        artist: String,
        duration: TimeInterval
    ) async -> ProcessedArtwork? {
        let normalized = TrackMetadataNormalizer.normalize(
            title: title,
            artist: artist,
            duration: duration
        )
        let query = normalized.broadSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return nil }

        let cacheKey = normalized.cacheKey as NSString
        if let cached = memoryCache.object(forKey: cacheKey) {
            return cached.artwork
        }

        guard let artworkURL = await searchBestArtworkURL(
            query: query,
            normalizedTokens: Set(normalized.tokens),
            targetDuration: duration
        ) else {
            return nil
        }

        guard !Task.isCancelled else { return nil }

        guard let imageData = await downloadImageData(from: artworkURL),
              !Task.isCancelled,
              let decoded = MusicArtworkProcessor.decode(from: imageData) else {
            return nil
        }

        memoryCache.setObject(ProcessedArtworkBox(artwork: decoded), forKey: cacheKey, cost: imageData.count)
        return decoded
    }

    private func searchBestArtworkURL(
        query: String,
        normalizedTokens: Set<String>,
        targetDuration: TimeInterval
    ) async -> URL? {
        var components = URLComponents(string: "https://itunes.apple.com/search")
        components?.queryItems = [
            URLQueryItem(name: "term", value: query),
            URLQueryItem(name: "media", value: "music"),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "5")
        ]
        guard let url = components?.url else { return nil }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 6.0
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        guard let (data, response) = try? await session.data(for: request),
              data.count <= maxSearchBytes,
              let http = response as? HTTPURLResponse,
              http.statusCode == 200,
              let decoded = try? JSONDecoder().decode(ITunesSearchResponse.self, from: data) else {
            return nil
        }

        let hasDuration = targetDuration.isFinite && targetDuration > 0
        var bestURL: URL?
        var bestScore = Int.min

        for item in decoded.results {
            guard let rawArt = item.artworkUrl100, !rawArt.isEmpty else { continue }
            let candText = "\(item.trackName ?? "") \(item.artistName ?? "")"
            let candTokens = Set(TrackMetadataNormalizer.tokenize(candText))
            let overlap = normalizedTokens.isEmpty ? 0 : normalizedTokens.intersection(candTokens).count
            guard normalizedTokens.isEmpty || overlap > 0 else { continue }

            var score = overlap * 50
            if hasDuration, let millis = item.trackTimeMillis, millis > 0 {
                let diff = abs((millis / 1000.0) - targetDuration)
                if diff <= 8.0 {
                    score += 120
                } else if diff <= 20.0 {
                    score += 40
                } else {
                    continue
                }
            }

            let upgraded = rawArt
                .replacingOccurrences(of: "100x100bb", with: "600x600bb")
                .replacingOccurrences(of: "http://", with: "https://")
            guard let url = URL(string: upgraded),
                  url.scheme == "https",
                  let host = url.host?.lowercased(),
                  host.hasSuffix("mzstatic.com") || host.hasSuffix("apple.com") else {
                continue
            }

            if score > bestScore {
                bestScore = score
                bestURL = url
            }
        }

        return bestURL
    }

    private func downloadImageData(from url: URL) async -> Data? {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 6.0
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")

        guard let (data, response) = try? await session.data(for: request),
              !data.isEmpty,
              data.count <= maxImageBytes,
              let http = response as? HTTPURLResponse,
              http.statusCode == 200 else {
            return nil
        }
        return data
    }
}

private nonisolated final class ProcessedArtworkBox: @unchecked Sendable {
    let artwork: ProcessedArtwork
    init(artwork: ProcessedArtwork) {
        self.artwork = artwork
    }
}
