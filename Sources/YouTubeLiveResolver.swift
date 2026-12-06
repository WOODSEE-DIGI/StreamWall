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

/// Resolves the channel's own live video from its public /live page.
///
/// YouTube's /live page is a watch page for the channel's current broadcast.
/// Its ytInitialPlayerResponse carries the authoritative videoDetails.videoId
/// plus isLiveContent, which avoids picking up "live now" recommendations from
/// other channels. Unlisted companion/vertical broadcasts are not listed
/// publicly, so they are left at whatever the user has configured.
struct YouTubeLiveResolver {
    private static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 Safari/605.1.15"
    private static let playerResponseMarker = "var ytInitialPlayerResponse = "

    static func resolve(channelID: String) async throws -> YouTubeLiveIDs {
        let urlString = "https://www.youtube.com/channel/\(channelID)/live"
        guard let url = URL(string: urlString) else {
            throw YouTubeLiveResolverError.noLiveBroadcast
        }
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let html = String(data: data, encoding: .utf8),
              let playerResponse = jsonValue(in: html, marker: playerResponseMarker),
              let videoDetails = playerResponse["videoDetails"] as? [String: Any],
              videoDetails["isLiveContent"] as? Bool == true,
              let id = videoDetails["videoId"] as? String else {
            throw YouTubeLiveResolverError.noLiveBroadcast
        }
        return YouTubeLiveIDs(landscape: id, vertical: nil)
    }

    private static func jsonValue(in html: String, marker: String) -> [String: Any]? {
        guard let start = html.range(of: marker)?.upperBound,
              let end = html.range(of: ";</script>", range: start..<html.endIndex)?.lowerBound,
              let data = String(html[start..<end]).data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data),
              let dict = object as? [String: Any] else {
            return nil
        }
        return dict
    }
}
