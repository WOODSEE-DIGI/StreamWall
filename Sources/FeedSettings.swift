import Foundation

/// The four monitor panes, in the same arrangement as the Freeform mock-up.
enum FeedID: String, CaseIterable, Sendable {
    case twitchLandscape
    case twitchPortrait
    case youtubeLandscape
    case youtubePortrait
}

/// Persistable configuration shared by the native settings UI and the dashboard.
struct FeedSettings: Codable, Sendable, Equatable {
    var twitchChannel: String = "woodseeart"
    var youtubeChannelID: String = "UCFji-npjTficSNg6BeqAM-g"

    var twitchLandscapeOverride: String = ""
    var twitchPortraitOverride: String = ""
    var youtubeLandscapeOverride: String = ""
    var youtubePortraitOverride: String = ""

    var muted: Bool = true
    var verticalHint: Bool = true
    var autoPlaceOnPortraitDisplay: Bool = true

    func override(for feed: FeedID) -> String {
        switch feed {
        case .twitchLandscape: return twitchLandscapeOverride
        case .twitchPortrait: return twitchPortraitOverride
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
