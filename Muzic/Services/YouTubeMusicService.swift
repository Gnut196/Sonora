import Foundation
import YouTubeKit

struct YouTubeSearchPage: Sendable {
    let tracks: [OnlineTrack]
    let continuationToken: String?
}

struct ResolvedAudioStream: Sendable {
    let url: URL
    let fileExtension: String
    let resolvedAt: Date
    let bitrate: Int?

    var isLikelyExpired: Bool {
        // Refresh proactively after 25 minutes to avoid 403 expiration errors
        Date().timeIntervalSince(resolvedAt) > 25 * 60
    }
}

enum YouTubeMusicError: LocalizedError {
    case invalidQuery
    case networkFailure(String)
    case invalidResponse
    case noPlayableAudioStream

    var errorDescription: String? {
        switch self {
        case .invalidQuery:
            return "Từ khóa tìm kiếm không hợp lệ."
        case .networkFailure(let detail):
            return "Lỗi kết nối YouTube: \(detail)"
        case .invalidResponse:
            return "Không thể đọc dữ liệu trả về từ YouTube."
        case .noPlayableAudioStream:
            return "Không tìm thấy luồng âm thanh .m4a tương thích cho bài hát này."
        }
    }
}

actor YouTubeMusicService {
    static let shared = YouTubeMusicService()

    private let session: URLSession
    private var streamCache: [String: ResolvedAudioStream] = [:]

    /// InnerTube protobuf search filter `sp` for Type = Video ONLY (excludes Channels, Playlists, Movies).
    private static let videoOnlySearchParam = "EgIQAQ=="

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 35
        self.session = URLSession(configuration: config)
    }

    // MARK: - InnerTube Video-Only Search

    func search(query: String, continuationToken: String? = nil) async throws -> YouTubeSearchPage {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || continuationToken != nil else {
            throw YouTubeMusicError.invalidQuery
        }

        guard let endpoint = URL(string: "https://www.youtube.com/youtubei/v1/search?prettyPrint=false") else {
            throw YouTubeMusicError.invalidResponse
        }

        var body: [String: Any] = [
            "context": [
                "client": [
                    "clientName": "WEB",
                    "clientVersion": "2.20250301.00.00",
                    "hl": "vi",
                    "gl": "VN"
                ]
            ]
        ]

        if let continuationToken, !continuationToken.isEmpty {
            body["continuation"] = continuationToken
        } else {
            body["query"] = trimmed
            body["params"] = Self.videoOnlySearchParam
        }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("https://www.youtube.com", forHTTPHeaderField: "Origin")
        request.setValue("https://www.youtube.com/", forHTTPHeaderField: "Referer")
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Safari/605.1.15",
            forHTTPHeaderField: "User-Agent"
        )
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw YouTubeMusicError.networkFailure(error.localizedDescription)
        }

        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw YouTubeMusicError.networkFailure("HTTP \(http.statusCode)")
        }

        guard let rootJSON = try? JSONSerialization.jsonObject(with: data) else {
            throw YouTubeMusicError.invalidResponse
        }

        return parseSearchResponse(rootJSON)
    }

    // MARK: - Audio Stream Extraction via alexeichhorn/YouTubeKit

    func resolveAudioStream(videoID: String, forceRefresh: Bool = false) async throws -> ResolvedAudioStream {
        if !forceRefresh, let cached = streamCache[videoID], !cached.isLikelyExpired {
            return cached
        }

        let youtube = YouTube(videoID: videoID)
        let allStreams = try await youtube.streams

        // Prefer audio-only streams that are natively playable in AVPlayer (`.m4a` AAC)
        let playableAudioOnly = allStreams
            .filterAudioOnly()
            .filter { $0.isNativelyPlayable }

        let chosenStream: YouTubeKit.Stream? =
            playableAudioOnly
                .filter { $0.fileExtension == .m4a }
                .highestAudioBitrateStream()
            ?? playableAudioOnly.highestAudioBitrateStream()
            ?? allStreams
                .filterVideoAndAudio()
                .filter { $0.isNativelyPlayable }
                .highestAudioBitrateStream()

        guard let stream = chosenStream else {
            throw YouTubeMusicError.noPlayableAudioStream
        }

        // Important YouTubeKit 0.4.12 safeguard: wait until YouTube's earliest valid timestamp to prevent 403
        try await stream.waitUntilAvailable()

        let resolved = ResolvedAudioStream(
            url: stream.url,
            fileExtension: stream.fileExtension == .unknown ? "m4a" : stream.fileExtension.rawValue,
            resolvedAt: .now,
            bitrate: stream.bitrate
        )

        streamCache[videoID] = resolved
        return resolved
    }

    func invalidateStreamCache(for videoID: String) {
        streamCache.removeValue(forKey: videoID)
    }

    // MARK: - Defensive InnerTube JSON Parsing

    private func parseSearchResponse(_ json: Any) -> YouTubeSearchPage {
        var collectedTracks: [OnlineTrack] = []
        var seenVideoIDs: Set<String> = []
        var continuationToken: String?

        func walk(_ node: Any) {
            if let dict = node as? [String: Any] {
                // Skip non-video shelves cleanly (Shorts shelves, channel cards, playlist cards, ads)
                if dict["reelShelfRenderer"] != nil ||
                    dict["channelRenderer"] != nil ||
                    dict["playlistRenderer"] != nil ||
                    dict["promotedSparklesWebRenderer"] != nil {
                    return
                }

                if let videoRenderer = dict["videoRenderer"] as? [String: Any] {
                    if let track = parseVideoRenderer(videoRenderer),
                       seenVideoIDs.insert(track.videoID).inserted {
                        collectedTracks.append(track)
                    }
                    return
                }

                if continuationToken == nil,
                   let contRenderer = dict["continuationItemRenderer"] as? [String: Any],
                   let endpoint = contRenderer["continuationEndpoint"] as? [String: Any],
                   let command = endpoint["continuationCommand"] as? [String: Any],
                   let token = command["token"] as? String,
                   !token.isEmpty {
                    continuationToken = token
                    return
                }

                for value in dict.values {
                    walk(value)
                }
            } else if let array = node as? [Any] {
                for element in array {
                    walk(element)
                }
            }
        }

        walk(json)
        return YouTubeSearchPage(tracks: collectedTracks, continuationToken: continuationToken)
    }

    /// Safely parses a single `videoRenderer`, strictly excluding items without a valid `videoId`,
    /// livestreams / premieres without fixed duration, and YouTube Shorts.
    private func parseVideoRenderer(_ dict: [String: Any]) -> OnlineTrack? {
        guard let rawVideoID = dict["videoId"] as? String else { return nil }
        let videoID = rawVideoID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !videoID.isEmpty else { return nil }

        // Exclude Shorts that expose a reelWatchEndpoint
        if let nav = dict["navigationEndpoint"] as? [String: Any],
           nav["reelWatchEndpoint"] != nil {
            return nil
        }

        // Exclude LIVE or UPCOMING items via badges
        if let badges = dict["badges"] as? [[String: Any]] {
            for badge in badges {
                if let renderer = badge["metadataBadgeRenderer"] as? [String: Any] {
                    let style = (renderer["style"] as? String)?.uppercased() ?? ""
                    let label = (renderer["label"] as? String)?.uppercased() ?? ""
                    if style.contains("LIVE") || label.contains("LIVE") || label.contains("TRỰC TIẾP") || label.contains("PREMIERE") {
                        return nil
                    }
                }
            }
        }

        // Exclude LIVE or SHORTS overlay markers
        if let overlays = dict["thumbnailOverlays"] as? [[String: Any]] {
            for overlay in overlays {
                if let timeOverlay = overlay["thumbnailOverlayTimeStatusRenderer"] as? [String: Any] {
                    let style = (timeOverlay["style"] as? String)?.uppercased() ?? ""
                    if style == "LIVE" || style == "SHORTS" || style == "UPCOMING" {
                        return nil
                    }
                }
            }
        }

        // Require a valid fixed duration (automatically excludes livestreams & broken cards)
        let durationText = extractText(dict["lengthText"])?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let durationText,
              let parsedDuration = TimeFormatter.parseDurationText(durationText),
              parsedDuration >= 15 else {
            return nil
        }

        let title = extractText(dict["title"])?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !title.isEmpty else { return nil }

        let artist = extractText(dict["ownerText"])
            ?? extractText(dict["longBylineText"])
            ?? extractText(dict["shortBylineText"])
            ?? "YouTube"

        let viewCountText = extractText(dict["shortViewCountText"]) ?? extractText(dict["viewCountText"])
        let thumbnailURL = extractBestThumbnailURL(from: dict["thumbnail"], videoID: videoID)

        return OnlineTrack(
            videoID: videoID,
            title: title,
            artist: artist.trimmingCharacters(in: .whitespacesAndNewlines),
            duration: parsedDuration,
            durationText: durationText,
            thumbnailURL: thumbnailURL,
            viewCountText: viewCountText
        )
    }

    private func extractText(_ node: Any?) -> String? {
        guard let dict = node as? [String: Any] else { return nil }
        if let simple = dict["simpleText"] as? String, !simple.isEmpty {
            return simple
        }
        if let runs = dict["runs"] as? [[String: Any]] {
            let joined = runs.compactMap { $0["text"] as? String }.joined()
            return joined.isEmpty ? nil : joined
        }
        return nil
    }

    private func extractBestThumbnailURL(from node: Any?, videoID: String) -> URL? {
        if let dict = node as? [String: Any],
           let thumbnails = dict["thumbnails"] as? [[String: Any]] {
            let best = thumbnails.max { lhs, rhs in
                let lw = (lhs["width"] as? Int) ?? 0
                let rw = (rhs["width"] as? Int) ?? 0
                return lw < rw
            }
            if var rawURL = best?["url"] as? String, !rawURL.isEmpty {
                if rawURL.hasPrefix("//") {
                    rawURL = "https:" + rawURL
                }
                if let url = URL(string: rawURL) {
                    return url
                }
            }
        }
        return URL(string: "https://i.ytimg.com/vi/\(videoID)/hqdefault.jpg")
    }
}
