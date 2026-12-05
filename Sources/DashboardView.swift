import AppKit
import SwiftUI

struct DashboardView: View {
    private static let phoneViewport = CGSize(width: 390, height: 844)

    @Environment(SettingsStore.self) private var store
    @State private var dashboardURL: URL?
    @State private var errorMessage: String?
    @State private var hostingWindow: NSWindow?
    @State private var paneRects: [String: PaneRect] = [:]
    @State private var twitchReload: [String: Int] = [:]

    var body: some View {
        Group {
            if let dashboardURL {
                DashboardWebView(
                    url: dashboardURL,
                    configurationScript: configurationScript,
                    paneRects: $paneRects,
                    onTwitchLogin: {
                        TwitchAuthPopout.shared.open()
                    },
                    reloadFeed: { feedID in
                        twitchReload[feedID, default: 0] += 1
                    }
                )
                .id(configurationScript)
                .overlay(alignment: .topLeading) {
                    ForEach(["twitch-landscape", "twitch-portrait"], id: \.self) { feedID in
                        if let rect = paneRects[feedID] {
                            Group {
                                if feedID == "twitch-portrait" {
                                    MobileTwitchPane(
                                        url: twitchPaneURL(
                                            override: store.settings.twitchPortraitOverride,
                                            mobile: true
                                        ),
                                        reloadToken: twitchReload[feedID] ?? 0
                                    )
                                } else {
                                    TwitchPane(
                                        url: twitchPaneURL(
                                            override: store.settings.twitchLandscapeOverride,
                                            mobile: false
                                        ),
                                        reloadToken: twitchReload[feedID] ?? 0,
                                        mobile: false
                                    )
                                }
                            }
                            .frame(width: rect.width, height: rect.height)
                            .clipped()
                            .offset(x: rect.x, y: rect.y)
                        }
                    }
                }
            } else if let errorMessage {
                failureView(message: errorMessage)
            } else {
                ProgressView("Starting local dashboard…")
                    .controlSize(.regular)
            }
        }
        .background(Color(red: 0.04, green: 0.05, blue: 0.07))
        .background(WindowAccessor(window: $hostingWindow))
        .task { await start() }
        .onChange(of: hostingWindow) { _, window in
            if let window { placeOnPortraitDisplayIfNeeded(window) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .streamwallTwitchAuthFinished)) { _ in
            twitchReload["twitch-landscape", default: 0] += 1
            twitchReload["twitch-portrait", default: 0] += 1
        }
    }

    private func failureView(message: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 36))
                .foregroundStyle(.orange)
            Text("StreamWall could not start the local dashboard")
                .font(.headline)
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Retry") {
                Task { await start() }
            }
        }
        .padding(32)
    }

    @MainActor
    private func start() async {
        guard let root = Bundle.main.resourceURL?.appendingPathComponent("Dashboard") else {
            errorMessage = DashboardServerError.noBundledDashboard.localizedDescription
            return
        }
        do {
            let port = try await LocalDashboardServer.shared.start(rootURL: root)
            dashboardURL = URL(string: "http://localhost:\(port)/index.html")
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func twitchPaneURL(override: String, mobile: Bool) -> URL {
        let trimmed = override.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty, let url = URL(string: trimmed), url.scheme != nil {
            return url
        }
        if mobile {
            return URL(string: "https://m.twitch.tv/\(store.settings.twitchChannel)")!
        }
        var components = URLComponents(string: "https://player.twitch.tv/")!
        components.queryItems = [
            URLQueryItem(name: "channel", value: store.settings.twitchChannel),
            URLQueryItem(name: "parent", value: "localhost"),
            URLQueryItem(name: "muted", value: String(store.settings.muted)),
            URLQueryItem(name: "autoplay", value: "true")
        ]
        return components.url ?? URL(string: "https://player.twitch.tv/")!
    }

    private var configurationScript: String {
        let encoder = JSONEncoder()
        guard let data = try? encoder.encode(store.settings),
              let json = String(data: data, encoding: .utf8) else {
            return "window.StreamWallConfig = {};"
        }
        return "window.StreamWallConfig = \(json);"
    }

    @MainActor
    private func placeOnPortraitDisplayIfNeeded(_ window: NSWindow) {
        guard store.settings.autoPlaceOnPortraitDisplay,
              !window.styleMask.contains(.fullScreen),
              let portraitScreen = NSScreen.screens.first(where: { $0.frame.height > $0.frame.width }) else {
            return
        }

        let target = NSRect(
            x: portraitScreen.frame.midX - window.frame.width / 2,
            y: portraitScreen.frame.midY - window.frame.height / 2,
            width: window.frame.width,
            height: window.frame.height
        )
        window.setFrame(target, display: true)

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            guard !window.styleMask.contains(.fullScreen) else { return }
            window.toggleFullScreen(nil)
        }
    }
}

private struct WindowAccessor: NSViewRepresentable {
    @Binding var window: NSWindow?

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { window = view.window }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
