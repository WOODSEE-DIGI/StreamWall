import Foundation

/// The public video IDs currently published by the configured YouTube channel.
struct YouTubeLiveIDs: Sendable {
    let landscape: String
    let vertical: String?
}

enum YouTubeLiveResolverError: LocalizedError {
    case noVideoIDFound

    var errorDescription: String? {
        "YouTube did not publish a video ID for this channel."
    }
}

/// Discovers the live video IDs from a channel's public /live and /streams
/// pages. YouTube creates a new video ID for each broadcast, so pinned URLs
/// go stale; resolving them automatically keeps both panes on the live feed.
struct YouTubeLiveResolver {
    private static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 Safari/605.1.15"
    private static let initialDataMarker = "var ytInitialData = "

    static func resolve(channelID: String) async throws -> YouTubeLiveIDs {
        async let livePage = fetchHTML("https://www.youtube.com/channel/\(channelID)/live")
        async let streamsPage = fetchHTML("https://www.youtube.com/channel/\(channelID)/streams")
        let (liveHTML, streamsHTML) = try await (livePage, streamsPage)

        let liveData = initialData(in: liveHTML)
        let streamsData = initialData(in: streamsHTML)

        // Only entries marked LIVE are considered; otherwise recommendations
        // and past videos can be mistaken for the current broadcast.
        let liveIDs = liveData.map { liveVideoIDs(in: $0) } ?? []
        let streamIDs = streamsData.map { liveVideoIDs(in: $0) } ?? []

        let landscape = liveIDs.first ?? streamIDs.first ?? firstVideoID(in: liveData ?? [:])
        guard let landscape else {
            throw YouTubeLiveResolverError.noVideoIDFound
        }

        // The vertical ingest key publishes a companion video. If only one
        // broadcast is live, mirror it rather than replaying an older video.
        let vertical = streamIDs.first { $0 != landscape } ?? landscape
        return YouTubeLiveIDs(landscape: landscape, vertical: vertical)
    }

    private static func fetchHTML(_ urlString: String) async throws -> String {
        guard let url = URL(string: urlString) else {
            throw YouTubeLiveResolverError.noVideoIDFound
        }
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw YouTubeLiveResolverError.noVideoIDFound
        }
        return String(data: data, encoding: .utf8) ?? ""
    }

    private static func initialData(in html: String) -> [String: Any]? {
        guard let start = html.range(of: initialDataMarker)?.upperBound,
              let end = html.range(of: ";</script>", range: start..<html.endIndex)?.lowerBound,
              let data = String(html[start..<end]).data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data),
              let dict = object as? [String: Any] else {
            return nil
        }
        return dict
    }

    private static let rendererKeys: Set<String> = [
        "lockupViewModel", "videoRenderer", "gridVideoRenderer", "videoLockupViewModel"
    ]

    private static func liveVideoIDs(in json: [String: Any]) -> [String] {
        var ids: [String] = []

        func walk(_ value: Any) {
            if let dict = value as? [String: Any] {
                for (key, child) in dict {
                    if rendererKeys.contains(key), let renderer = child as? [String: Any],
                       let id = renderer["contentId"] as? String ?? renderer["videoId"] as? String,
                       hasLiveBadge(renderer) {
                        ids.append(id)
                    }
                    walk(child)
                }
            } else if let array = value as? [Any] {
                array.forEach(walk)
            }
        }

        walk(json)
        return unique(ids)
    }

    private static func firstVideoID(in json: [String: Any]) -> String? {
        var found: String?

        func walk(_ value: Any) {
            guard found == nil else { return }
            if let dict = value as? [String: Any] {
                for (key, child) in dict {
                    if rendererKeys.contains(key), let renderer = child as? [String: Any],
                       let id = renderer["contentId"] as? String ?? renderer["videoId"] as? String {
                        found = id
                        return
                    }
                    walk(child)
                }
            } else if let array = value as? [Any] {
                for item in array where found == nil { walk(item) }
            }
        }

        walk(json)
        return found
    }

    private static func hasLiveBadge(_ renderer: [String: Any]) -> Bool {
        guard let data = try? JSONSerialization.data(withJSONObject: renderer),
              let text = String(data: data, encoding: .utf8) else { return false }
        return text.contains("\"LIVE\"") || text.contains("liveBadge")
    }

    private static func unique(_ ids: [String]) -> [String] {
        var seen = Set<String>()
        return ids.filter { seen.insert($0).inserted }
    }
}
