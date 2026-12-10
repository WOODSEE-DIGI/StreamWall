import SwiftUI

struct SettingsView: View {
    @Environment(SettingsStore.self) private var store
    @State private var clientSecret: String = ""
    @State private var authMessage: String = ""

    var body: some View {
        @Bindable var store = store

        Form {
            Section("Channels") {
                LabeledContent("Twitch channel") {
                    TextField("woodseeart", text: $store.settings.twitchChannel)
                        .textFieldStyle(.roundedBorder)
                        .frame(minWidth: 240)
                }
                LabeledContent("YouTube channel ID") {
                    TextField("UC…", text: $store.settings.youtubeChannelID)
                        .textFieldStyle(.roundedBorder)
                        .frame(minWidth: 240)
                }
                LabeledContent("YouTube handle") {
                    TextField("channel-handle", text: $store.settings.youtubeChannelHandle)
                        .textFieldStyle(.roundedBorder)
                        .frame(minWidth: 240)
                }
                Text("Twitch Dual Format uses one broadcast: the 9:16 rendition is chosen for mobile viewers, so the landscape monitor is the only Twitch pane needed.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("YouTube sign-in") {
                LabeledContent("OAuth client ID") {
                    TextField("xxxx.apps.googleusercontent.com", text: $store.settings.youtubeOAuthClientID)
                        .textFieldStyle(.roundedBorder)
                        .frame(minWidth: 300)
                }
                LabeledContent("Client secret") {
                    SecureField("Stored in Keychain only", text: $clientSecret)
                        .textFieldStyle(.roundedBorder)
                        .frame(minWidth: 300)
                }
                Button(YouTubeOAuth.shared.isSignedIn ? "Sign in again" : "Sign in to YouTube") {
                    Task {
                        do {
                            try await YouTubeOAuth.shared.signIn(
                                clientID: store.settings.youtubeOAuthClientID,
                                clientSecret: clientSecret.isEmpty ? nil : clientSecret
                            )
                            authMessage = "Signed in. Live broadcast IDs will now update automatically."
                        } catch {
                            authMessage = error.localizedDescription
                        }
                    }
                }
                if !authMessage.isEmpty {
                    Text(authMessage).font(.caption).foregroundStyle(.secondary)
                }
                Text("One-time setup: create a Google OAuth client (Desktop app) with the youtube.readonly scope, create it as a Desktop app — no redirect URI needs to be registered. Paste its client ID and secret here; the secret and tokens stay in the Keychain. Sign-in opens in a pop-out window in Google Chrome and reuses your signed-in Chrome session.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Feed URLs (optional)") {
                feedOverride(title: "Twitch · landscape", text: $store.settings.twitchLandscapeOverride)
                feedOverride(title: "YouTube · landscape", text: $store.settings.youtubeLandscapeOverride)
                feedOverride(title: "YouTube · vertical", text: $store.settings.youtubePortraitOverride)
                Text("YouTube publishes a separate 9:16 video for the vertical stream key. Right-click the live window in Chrome and choose Copy embed code, then paste the https://www.youtube.com/embed/<ID> URL here (youtu.be links are converted automatically). Never paste stream keys here.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Behaviour") {
                Picker("Appearance", selection: $store.settings.theme) {
                    Text("System").tag(DashboardTheme.system)
                    Text("Light").tag(DashboardTheme.light)
                    Text("Dark").tag(DashboardTheme.dark)
                }
                Toggle("Start feeds muted", isOn: $store.settings.muted)
                Picker("On launch, move to the portrait display:", selection: $store.settings.launchPlacement) {
                    Text("Top half").tag(LaunchPlacement.topHalf)
                    Text("Bottom half").tag(LaunchPlacement.bottomHalf)
                    Text("Full screen").tag(LaunchPlacement.fullScreen)
                    Text("Keep last window position").tag(LaunchPlacement.keepPosition)
                }
                Text("Half-screen is the default so StreamWall never covers the whole portrait monitor. Full screen stays available as an opt-in.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Button("Restore Defaults") {
                    store.resetToDefaults()
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 560, height: 540)
        .onAppear { clientSecret = KeychainStore.read(YouTubeOAuth.clientSecretKey) ?? "" }
    }

    private func feedOverride(title: String, text: Binding<String>) -> some View {
        LabeledContent(title) {
            TextField("Automatic (channel embed)", text: text)
                .textFieldStyle(.roundedBorder)
                .frame(minWidth: 300)
        }
    }
}
