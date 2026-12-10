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
                    if let rect = paneRects["twitch-landscape"] {
                        // Keep a hairline inside the dashboard frame so the
                        // native WebView never covers its border.
                        let inset: CGFloat = 2
                        TwitchPane(
                            url: twitchPaneURL(override: store.settings.twitchLandscapeOverride),
                            reloadToken: twitchReload["twitch-landscape"] ?? 0
                        )
                        .frame(
                            width: max(0, rect.width - inset * 2),
                            height: max(0, rect.height - inset * 2)
                        )
                        .clipped()
                        .offset(x: rect.x + inset, y: rect.y + inset)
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
        .task {
            // YouTube assigns a new video ID to every broadcast. Keep the
            // panes pointed at the current live videos without user input.
            while !Task.isCancelled {
                await refreshYouTubeLiveIDs()
                guard (try? await Task.sleep(for: .seconds(60))) != nil else { break }
            }
        }
        .onChange(of: hostingWindow) { _, window in
            if let window { placeOnPortraitDisplayIfNeeded(window) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .streamwallTwitchAuthFinished)) { _ in
            twitchReload["twitch-landscape", default: 0] += 1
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
    private func refreshYouTubeLiveIDs() async {
        var landscape: String?
        var vertical: String?

        // Signed-in users get both broadcasts from the YouTube Data API,
        // including the unlisted vertical companion. Otherwise fall back to
        // public discovery.
        if YouTubeOAuth.shared.isSignedIn,
           let ids = try? await YouTubeOAuth.liveVideoIDs(), !ids.isEmpty {
            landscape = ids[0]
            vertical = ids.count > 1 ? ids[1] : nil
        } else if let resolved = try? await YouTubeLiveResolver.resolve(channelID: store.settings.youtubeChannelID) {
            landscape = resolved.landscape
            vertical = resolved.vertical
        }

        var updated = store.settings
        if let landscape { updated.youtubeLandscapeOverride = "https://www.youtube.com/embed/\(landscape)" }
        if let vertical { updated.youtubePortraitOverride = "https://www.youtube.com/embed/\(vertical)" }
        updated.youtubeLiveAvailable = landscape != nil
        if updated != store.settings {
            store.settings = updated
        }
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

    private func twitchPaneURL(override: String) -> URL {
        let trimmed = override.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty, let url = URL(string: trimmed), url.scheme != nil {
            return url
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

    /// Applies the configured launch placement to the window. Half-screen
    /// modes keep StreamWall to the top or bottom half of the portrait
    /// display; full screen is only entered when explicitly chosen.
    @MainActor
    private func placeOnPortraitDisplayIfNeeded(_ window: NSWindow) {
        guard !window.styleMask.contains(.fullScreen) else { return }
        let placement = store.settings.launchPlacement
        guard placement != .keepPosition,
              let portraitScreen = NSScreen.screens.first(where: { $0.frame.height > $0.frame.width }) else {
            return
        }

        switch placement {
        case .topHalf, .bottomHalf:
            // visibleFrame avoids the menu bar and the Dock when they live
            // on the portrait display; on this machine it is the full screen.
            let visible = portraitScreen.visibleFrame
            let halfHeight = (visible.height / 2).rounded()
            let originY = placement == .topHalf ? visible.maxY - halfHeight : visible.minY
            window.setFrame(
                NSRect(x: visible.minX, y: originY, width: visible.width, height: halfHeight),
                display: true
            )

        case .fullScreen:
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

        case .keepPosition:
            break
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
