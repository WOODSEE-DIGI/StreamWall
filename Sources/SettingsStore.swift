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
            self.settings = decoded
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
