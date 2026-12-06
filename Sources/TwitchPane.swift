import AppKit
import SwiftUI
import WebKit

/// Twitch's player loaded in the landscape pane. The app overlays this native
/// WebView on the dashboard mount so a signed-in, first-party session can
/// satisfy Twitch's rating gate.
struct TwitchPane: NSViewRepresentable {
    let url: URL
    let reloadToken: Int

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.mediaTypesRequiringUserActionForPlayback = []

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.autoresizingMask = [.width, .height]
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator

        // Host view clips the player to the pane reported by the dashboard.
        let host = NSView()
        host.wantsLayer = true
        host.layer?.masksToBounds = true
        host.layer?.backgroundColor = NSColor.black.cgColor
        webView.frame = host.bounds
        host.addSubview(webView)

        context.coordinator.webView = webView
        context.coordinator.load(url, in: webView)
        return host
    }

    func updateNSView(_ host: NSView, context: Context) {
        guard let webView = context.coordinator.webView else { return }
        webView.frame = host.bounds
        context.coordinator.update(url: url, reloadToken: reloadToken, in: webView)
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        fileprivate var webView: WKWebView?
        private var loadedURL: URL?
        private var lastReloadToken = 0

        func load(_ url: URL, in webView: WKWebView) {
            guard loadedURL != url else { return }
            loadedURL = url
            webView.load(URLRequest(url: url))
        }

        func update(url: URL, reloadToken: Int, in webView: WKWebView) {
            load(url, in: webView)
            guard reloadToken != lastReloadToken else { return }
            lastReloadToken = reloadToken
            webView.reload()
        }

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            guard let url = navigationAction.request.url else { return nil }
            let popup = WKWebView(frame: .zero, configuration: configuration)
            Task { @MainActor in
                TwitchAuthPopout.shared.present(popup, url: url)
            }
            return popup
        }
    }
}
