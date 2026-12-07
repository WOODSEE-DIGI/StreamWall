import Foundation

/// The public video IDs currently published by the configured YouTube channel.
struct YouTubeLiveIDs: Sendable {
    let landscape: String
    let vertical: String?
}

enum YouTubeLiveResolverError: LocalizedError {
    case noLiveBroadcast

    var errorDescription: String? {
        "The channel is not publishing a live broadcast."
    }
}

/// Resolves the channel's own live videos from its public pages.
///
/// The channel's /live page is a watch page for its current broadcast, so
/// ytInitialPlayerResponse.videoDetails is authoritative for the landscape
/// feed and avoids other creators' "live now" recommendations. The companion
/// 9:16 broadcast is only discoverable if it is public/listed on the channel;
/// then it appears as a LIVE renderer on /streams.
struct YouTubeLiveResolver {
    private static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 Safari/605.1.15"
    private static let initialDataMarker = "var ytInitialData = "
    private static let playerResponseMarker = "var ytInitialPlayerResponse = "
    private static let rendererKeys: Set<String> = [
        "lockupViewModel", "videoRenderer", "gridVideoRenderer", "videoLockupViewModel"
    ]

    static func resolve(channelID: String) async throws -> YouTubeLiveIDs {
        async let liveHTML = fetchHTML("https://www.youtube.com/channel/\(channelID)/live")
        async let streamsHTML = fetchHTML("https://www.youtube.com/channel/\(channelID)/streams")
        let (live, streams) = try await (liveHTML, streamsHTML)

        guard let playerResponse = jsonObject(in: live, marker: playerResponseMarker),
              let videoDetails = playerResponse["videoDetails"] as? [String: Any],
              videoDetails["isLiveContent"] as? Bool == true,
              let mainID = videoDetails["videoId"] as? String else {
            throw YouTubeLiveResolverError.noLiveBroadcast
        }

        let streamsData = jsonObject(in: streams, marker: initialDataMarker)
        let verticalID = streamsData.flatMap {
            liveRendererIDs(in: $0, channelID: channelID).first { $0 != mainID }
        }

        return YouTubeLiveIDs(landscape: mainID, vertical: verticalID)
    }

    private static func fetchHTML(_ urlString: String) async throws -> String {
        guard let url = URL(string: urlString) else {
            throw YouTubeLiveResolverError.noLiveBroadcast
        }
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw YouTubeLiveResolverError.noLiveBroadcast
        }
        return String(data: data, encoding: .utf8) ?? ""
    }

    /// Extracts a JSON object from `var <name> = { ... };` using brace matching
    /// so embedded `;</script>` strings cannot truncate it.
    private static func jsonObject(in html: String, marker: String) -> [String: Any]? {
        guard let start = html.range(of: marker)?.upperBound else { return nil }
        var depth = 0
        var inString = false
        var escaped = false
        var end: String.Index?

        for index in html[start..<html.endIndex].indices {
            let character = html[index]
            if escaped {
                escaped = false
                continue
            }
            if character == "\\" {
                escaped = true
                continue
            }
            if character == "\"" {
                inString.toggle()
                continue
            }
            guard !inString else { continue }
            if character == "{" {
                depth += 1
            } else if character == "}" {
                depth -= 1
                if depth == 0 {
                    end = html.index(after: index)
                    break
                }
            }
        }
        guard let end else { return nil }
        guard let data = String(html[start..<end]).data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data),
              let dict = object as? [String: Any] else {
            return nil
        }
        return dict
    }

    private static func liveRendererIDs(in json: [String: Any], channelID: String) -> [String] {
        var ids: [String] = []

        func walk(_ value: Any) {
            if let dict = value as? [String: Any] {
                for (key, child) in dict {
                    if rendererKeys.contains(key), let renderer = child as? [String: Any],
                       let id = renderer["contentId"] as? String ?? renderer["videoId"] as? String,
                       isLiveRenderer(renderer),
                       belongsToChannel(renderer, channelID: channelID) {
                        ids.append(id)
                    }
                    walk(child)
                }
            } else if let array = value as? [Any] {
                array.forEach(walk)
            }
        }

        walk(json)
        var seen = Set<String>()
        return ids.filter { seen.insert($0).inserted }
    }

    private static func isLiveRenderer(_ renderer: [String: Any]) -> Bool {
        guard let data = try? JSONSerialization.data(withJSONObject: renderer),
              let text = String(data: data, encoding: .utf8) else { return false }
        return text.contains("\"LIVE\"") || text.contains("liveBadge")
    }

    private static func belongsToChannel(_ renderer: [String: Any], channelID: String) -> Bool {
        guard let data = try? JSONSerialization.data(withJSONObject: renderer),
              let text = String(data: data, encoding: .utf8) else { return false }
        if text.contains(channelID) { return true }
        let pattern = "browseId\":\"([A-Za-z0-9_-]+)\""
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return false }
        let matches = regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
        for match in matches where match.numberOfRanges > 1 {
            if let range = Range(match.range(at: 1), in: text), String(text[range]) != channelID {
                return false
            }
        }
        return true
    }
}
