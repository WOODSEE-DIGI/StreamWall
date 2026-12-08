import SwiftUI

@main
struct StreamWallApp: App {
    @State private var settingsStore = SettingsStore()

    var body: some Scene {
        WindowGroup {
            DashboardView()
                .environment(settingsStore)
                .frame(minWidth: 560, minHeight: 420)
                .onOpenURL { url in
                    YouTubeOAuth.shared.handleCallback(url)
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1200, height: 900)

        Settings {
            SettingsView()
                .environment(settingsStore)
        }
    }
}
