import AppKit
import SwiftUI
import WebKit

/// Twitch's player loaded in a pane. The portrait pane presents as an iPhone
/// so Twitch Dual Format selects its 9:16 mobile rendition.
struct TwitchPane: NSViewRepresentable {
    let url: URL
    let reloadToken: Int
    let mobile: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.mediaTypesRequiringUserActionForPlayback = []

        if mobile {
            configuration.userContentController.addUserScript(
                WKUserScript(
                    source: Self.mobileProfileScript,
                    injectionTime: .atDocumentStart,
                    forMainFrameOnly: true
                )
            )
        }

        let webView = WKWebView(frame: .zero, configuration: configuration)
        if mobile {
            webView.customUserAgent = Self.mobileUserAgent
        }
        webView.autoresizingMask = [.width, .height]
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        context.coordinator.load(url, in: webView)
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.update(url: url, reloadToken: reloadToken, in: webView)
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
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

    private static let mobileUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"

    private static let mobileProfileScript = """
    (function () {
      var ua = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1";
      Object.defineProperty(navigator, "userAgent", { get: function () { return ua; } });
      Object.defineProperty(navigator, "platform", { get: function () { return "iPhone"; } });
      Object.defineProperty(navigator, "maxTouchPoints", { get: function () { return 5; } });
      Object.defineProperty(navigator, "vendor", { get: function () { return "Apple Computer, Inc."; } });
      function setViewport() {
        var meta = document.querySelector('meta[name="viewport"]');
        if (!meta) {
          meta = document.createElement("meta");
          meta.name = "viewport";
          (document.head || document.documentElement).appendChild(meta);
        }
        meta.content = "width=device-width, initial-scale=1, maximum-scale=1";
      }
      function hideChrome() {
        var style = document.createElement("style");
        style.textContent = "[data-a-target='right-column'], .chat-shell, [data-a-target='top-bar'], [data-a-target='side-nav'] { display: none !important; }";
        (document.head || document.documentElement).appendChild(style);
      }
      if (document.readyState === "loading") {
        document.addEventListener("DOMContentLoaded", function () { setViewport(); hideChrome(); });
        window.addEventListener("load", function () { setViewport(); hideChrome(); });
      } else {
        setViewport();
        hideChrome();
      }
    })();
    """
}
