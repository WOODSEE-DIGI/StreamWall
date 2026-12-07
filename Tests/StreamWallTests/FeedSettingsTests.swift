import Foundation
import Testing
@testable import StreamWall

@Suite("Feed settings")
struct FeedSettingsTests {
    @Test("Defaults point at the requested channels") func defaults() {
        let settings = FeedSettings()
        #expect(settings.twitchChannel == "woodseeart")
        #expect(settings.youtubeChannelID == "UCFji-npjTficSNg6BeqAM-g")
        #expect(settings.youtubeChannelHandle == "Swift-Maestro")
        #expect(settings.youtubeOAuthClientID.isEmpty)
        #expect(settings.muted)
        #expect(settings.youtubeLiveAvailable)
        #expect(settings.autoPlaceOnPortraitDisplay)
        #expect(settings.theme == .system)
        #expect(settings.youtubeLandscapeOverride == "https://www.youtube.com/embed/Zzp0RwvOWDg")
        #expect(settings.youtubePortraitOverride == "https://www.youtube.com/embed/a0W-InKxGys")
    }

    @Test("Overrides are looked up per pane") func overrides() {
        var settings = FeedSettings()
        settings.twitchLandscapeOverride = "https://player.twitch.tv/?channel=woodseeart&parent=localhost"
        settings.youtubePortraitOverride = "https://www.youtube.com/embed/custom"
        #expect(settings.override(for: .twitchLandscape) == settings.twitchLandscapeOverride)
        #expect(settings.override(for: .youtubeLandscape) == settings.youtubeLandscapeOverride)
        #expect(settings.override(for: .youtubePortrait) == "https://www.youtube.com/embed/custom")
        #expect(FeedID.allCases.count == 3)
    }

    @Test("Older settings without a theme decode to system") func themeMigration() throws {
        let json = #"{"twitchChannel":"woodseeart"}"#
        let settings = try JSONDecoder().decode(FeedSettings.self, from: Data(json.utf8))
        #expect(settings.theme == .system)
    }

    @Test("Settings survive a Codable round trip") func codableRoundTrip() throws {
        var settings = FeedSettings()
        settings.youtubePortraitOverride = "https://www.youtube.com/embed/abc123"
        settings.autoPlaceOnPortraitDisplay = false
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(FeedSettings.self, from: data)
        #expect(decoded == settings)
    }
}
