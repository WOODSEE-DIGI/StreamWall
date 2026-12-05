import SwiftUI

struct SettingsView: View {
    @Environment(SettingsStore.self) private var store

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
                Text("Both Twitch panes use the same channel. Twitch Dual Format serves the horizontal or vertical rendition automatically.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Feed URLs (optional)") {
                feedOverride(title: "Twitch · landscape", text: $store.settings.twitchLandscapeOverride)
                feedOverride(title: "Twitch · vertical", text: $store.settings.twitchPortraitOverride)
                feedOverride(title: "YouTube · landscape", text: $store.settings.youtubeLandscapeOverride)
                feedOverride(title: "YouTube · vertical", text: $store.settings.youtubePortraitOverride)
                Text("YouTube vertical needs its own live broadcast's video ID: paste https://www.youtube.com/embed/<VIDEO_ID> here (the broadcast whose key ends 3t22). Twitch Dual Format has no separate vertical URL — its 9:16 rendition is only chosen by Twitch's mobile player.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Behaviour") {
                Toggle("Start feeds muted", isOn: $store.settings.muted)
                Toggle("Hint Twitch player to prefer vertical in the portrait pane", isOn: $store.settings.verticalHint)
                Toggle("Move to the portrait display and enter Full Screen on launch", isOn: $store.settings.autoPlaceOnPortraitDisplay)
            }

            Section {
                Button("Restore Defaults") {
                    store.resetToDefaults()
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 560, height: 540)
    }

    private func feedOverride(title: String, text: Binding<String>) -> some View {
        LabeledContent(title) {
            TextField("Automatic (channel embed)", text: text)
                .textFieldStyle(.roundedBorder)
                .frame(minWidth: 300)
        }
    }
}
