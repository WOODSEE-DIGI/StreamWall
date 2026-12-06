import Foundation
import Observation

@MainActor
@Observable
final class SettingsStore {
    var settings: FeedSettings {
        didSet { persist() }
    }

    private let userDefaults: UserDefaults

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        if let data = userDefaults.data(forKey: Self.storageKey),
           let decoded = try? JSONDecoder().decode(FeedSettings.self, from: data) {
            var migrated = decoded
            // Older installs stored empty YouTube overrides, which shadowed the
            // defaults. Fill each pane from its own public video ID.
            if migrated.youtubeLandscapeOverride.isEmpty {
                migrated.youtubeLandscapeOverride = defaultYouTubeLandscapeEmbedURL
            }
            if migrated.youtubePortraitOverride.isEmpty ||
                migrated.youtubePortraitOverride == previousYouTubeVerticalEmbedURL {
                migrated.youtubePortraitOverride = defaultYouTubeVerticalEmbedURL
            }
            self.settings = migrated
        } else {
            self.settings = FeedSettings()
        }
    }

    func resetToDefaults() {
        settings = FeedSettings()
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        userDefaults.set(data, forKey: Self.storageKey)
    }

    private static let storageKey = "streamwall.settings.v1"
}
