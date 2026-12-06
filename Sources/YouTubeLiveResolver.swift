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

    static func resolve(channelID: String) async throws -> YouTubeLiveIDs {
        async let livePage = fetchHTML("https://www.youtube.com/channel/\(channelID)/live")
        async let streamsPage = fetchHTML("https://www.youtube.com/channel/\(channelID)/streams")
        let (liveHTML, streamsHTML) = try await (livePage, streamsPage)

        let liveIDs = videoIDs(in: liveHTML)
        let streamIDs = videoIDs(in: streamsHTML)

        guard let landscape = liveIDs.first ?? streamIDs.first else {
            throw YouTubeLiveResolverError.noVideoIDFound
        }

        // The vertical ingest key publishes a companion video. When both are
        // live, /streams lists it alongside the main video.
        let candidates = streamIDs.filter { $0 != landscape }
        let vertical = candidates.first { isLiveEntry($0, in: streamsHTML) }
            ?? candidates.first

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

    private static let videoIDPattern = try? NSRegularExpression(
        pattern: #""(?:videoId|contentId)":"([A-Za-z0-9_-]{11})""#,
        options: []
    )

    private static func videoIDs(in html: String) -> [String] {
        guard let pattern = videoIDPattern else { return [] }
        let matches = pattern.matches(in: html, range: NSRange(html.startIndex..., in: html))
        var seen = Set<String>()
        return matches.compactMap { match in
            guard match.numberOfRanges > 1,
                  let range = Range(match.range(at: 1), in: html) else { return nil }
            let id = String(html[range])
            return seen.insert(id).inserted ? id : nil
        }
    }

    private static func isLiveEntry(_ id: String, in html: String) -> Bool {
        guard let pattern = videoIDPattern else { return false }
        let matches = pattern.matches(in: html, range: NSRange(html.startIndex..., in: html))
        for match in matches {
            guard match.numberOfRanges > 1,
                  let idRange = Range(match.range(at: 1), in: html),
                  html[idRange] == id,
                  let entryRange = Range(match.range, in: html) else { continue }
            let start = html.index(entryRange.lowerBound, offsetBy: -2000, limitedBy: html.startIndex) ?? html.startIndex
            let end = html.index(entryRange.upperBound, offsetBy: 4000, limitedBy: html.endIndex) ?? html.endIndex
            let window = String(html[start..<end])
            if window.contains("\"LIVE\"") || window.contains("liveBadge") || window.contains("\"isLive\":true") {
                return true
            }
        }
        return false
    }
}
