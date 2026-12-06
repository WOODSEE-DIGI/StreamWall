import Foundation

let defaultYouTubeLandscapeEmbedURL = "https://www.youtube.com/embed/Zzp0RwvOWDg"
let defaultYouTubeVerticalEmbedURL = "https://www.youtube.com/embed/kgclJtT-Kj8"

/// The three monitor panes, in the arrangement shown in the mock-up:
/// Twitch landscape over YouTube landscape on the left, YouTube vertical on the right.
enum FeedID: String, CaseIterable, Sendable {
    case twitchLandscape
    case youtubeLandscape
    case youtubePortrait
}

/// Persistable configuration shared by the native settings UI and the dashboard.
struct FeedSettings: Codable, Sendable, Equatable {
    var twitchChannel: String = "woodseeart"
    var youtubeChannelID: String = "UCFji-npjTficSNg6BeqAM-g"

    var twitchLandscapeOverride: String = ""
    var youtubeLandscapeOverride: String = defaultYouTubeLandscapeEmbedURL
    var youtubePortraitOverride: String = defaultYouTubeVerticalEmbedURL

    var muted: Bool = true
    var autoPlaceOnPortraitDisplay: Bool = true

    func override(for feed: FeedID) -> String {
        switch feed {
        case .twitchLandscape: return twitchLandscapeOverride
        case .youtubeLandscape: return youtubeLandscapeOverride
        case .youtubePortrait: return youtubePortraitOverride
        }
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
