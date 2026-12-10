import Foundation

let defaultYouTubeLandscapeEmbedURL = "https://www.youtube.com/embed/Zzp0RwvOWDg"
let defaultYouTubeVerticalEmbedURL = "https://www.youtube.com/embed/a0W-InKxGys"
let previousYouTubeVerticalEmbedURL = "https://www.youtube.com/embed/kgclJtT-Kj8"

/// The three monitor panes, in the arrangement shown in the mock-up:
/// Twitch landscape over YouTube landscape on the left, YouTube vertical on the right.
enum FeedID: String, CaseIterable, Sendable {
    case twitchLandscape
    case youtubeLandscape
    case youtubePortrait
}

enum DashboardTheme: String, Codable, Sendable {
    case system
    case light
    case dark
}

/// What StreamWall does with its window on the portrait display when it launches.
/// Half-screen placements are the default; full screen is kept only as an opt-in.
enum LaunchPlacement: String, Codable, Sendable {
    /// Fill the top half of the portrait display (default).
    case topHalf
    /// Fill the bottom half of the portrait display.
    case bottomHalf
    /// Center on the portrait display and enter macOS full screen.
    case fullScreen
    /// Leave the window where macOS restored it.
    case keepPosition
}

/// Persistable configuration shared by the native settings UI and the dashboard.
struct FeedSettings: Codable, Sendable, Equatable {
    var twitchChannel: String = "woodseeart"
    var youtubeChannelID: String = "UCFji-npjTficSNg6BeqAM-g"
    var youtubeChannelHandle: String = "Swift-Maestro"
    var youtubeOAuthClientID: String = ""

    var twitchLandscapeOverride: String = ""
    var youtubeLandscapeOverride: String = defaultYouTubeLandscapeEmbedURL
    var youtubePortraitOverride: String = defaultYouTubeVerticalEmbedURL

    var muted: Bool = true
    var youtubeLiveAvailable: Bool = true
    var theme: DashboardTheme = .system
    var launchPlacement: LaunchPlacement = .topHalf

    func override(for feed: FeedID) -> String {
        switch feed {
        case .twitchLandscape: return twitchLandscapeOverride
        case .youtubeLandscape: return youtubeLandscapeOverride
        case .youtubePortrait: return youtubePortraitOverride
        }
    }

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        twitchChannel = try container.decodeIfPresent(String.self, forKey: .twitchChannel) ?? "woodseeart"
        youtubeChannelID = try container.decodeIfPresent(String.self, forKey: .youtubeChannelID) ?? "UCFji-npjTficSNg6BeqAM-g"
        youtubeChannelHandle = try container.decodeIfPresent(String.self, forKey: .youtubeChannelHandle) ?? "Swift-Maestro"
        youtubeOAuthClientID = try container.decodeIfPresent(String.self, forKey: .youtubeOAuthClientID) ?? ""
        twitchLandscapeOverride = try container.decodeIfPresent(String.self, forKey: .twitchLandscapeOverride) ?? ""
        youtubeLandscapeOverride = try container.decodeIfPresent(String.self, forKey: .youtubeLandscapeOverride) ?? defaultYouTubeLandscapeEmbedURL
        youtubePortraitOverride = try container.decodeIfPresent(String.self, forKey: .youtubePortraitOverride) ?? defaultYouTubeVerticalEmbedURL
        muted = try container.decodeIfPresent(Bool.self, forKey: .muted) ?? true
        youtubeLiveAvailable = try container.decodeIfPresent(Bool.self, forKey: .youtubeLiveAvailable) ?? true
        theme = try container.decodeIfPresent(DashboardTheme.self, forKey: .theme) ?? .system
        launchPlacement = try container.decodeIfPresent(LaunchPlacement.self, forKey: .launchPlacement) ?? .topHalf
    }
}

enum DashboardServerError: LocalizedError {
    case couldNotCreateListener(Error)
    case listenerFailed(Error)
    case startAlreadyInProgress
    case noBundledDashboard

    var errorDescription: String? {
        switch self {
        case .couldNotCreateListener(let error):
            "Could not create the local dashboard listener: \(error.localizedDescription)"
        case .listenerFailed(let error):
            "Local dashboard listener failed: \(error.localizedDescription)"
        case .startAlreadyInProgress:
            "The local dashboard listener is already starting."
        case .noBundledDashboard:
            "The Dashboard resources are missing from the app bundle."
        }
    }
}
