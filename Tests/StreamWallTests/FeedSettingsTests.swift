import Foundation
import Testing
@testable import StreamWall

@Suite("Feed settings")
struct FeedSettingsTests {
    @Test("Defaults point at the requested channels") func defaults() {
        let settings = FeedSettings()
        #expect(settings.twitchChannel == "woodseeart")
        #expect(settings.youtubeChannelID == "UCFji-npjTficSNg6BeqAM-g")
        #expect(settings.muted)
        #expect(settings.autoPlaceOnPortraitDisplay)
    }

    @Test("Overrides are looked up per pane") func overrides() {
        var settings = FeedSettings()
        settings.twitchPortraitOverride = "https://player.twitch.tv/?channel=woodseeart&parent=localhost"
        #expect(settings.override(for: .twitchPortrait) == settings.twitchPortraitOverride)
        #expect(settings.override(for: .twitchLandscape).isEmpty)
        #expect(FeedID.allCases.count == 4)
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
