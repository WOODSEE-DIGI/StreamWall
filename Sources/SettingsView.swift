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
                LabeledContent("YouTube handle") {
                    TextField("channel-handle", text: $store.settings.youtubeChannelHandle)
                        .textFieldStyle(.roundedBorder)
                        .frame(minWidth: 240)
                }
                Text("Twitch Dual Format uses one broadcast: the 9:16 rendition is chosen for mobile viewers, so the landscape monitor is the only Twitch pane needed.")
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
