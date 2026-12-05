import AppKit
import SwiftUI
import WebKit

/// Twitch channel page rendered with an iPhone user agent inside the portrait
/// pane. The WebView fills its pane bounds exactly — no transforms, no overflow.
struct MobileTwitchPane: NSViewRepresentable {
    let url: URL
    let reloadToken: Int

    private static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.userContentController.addUserScript(
            WKUserScript(source: Self.mobileScript, injectionTime: .atDocumentStart, forMainFrameOnly: true)
        )

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.customUserAgent = Self.userAgent
        webView.autoresizingMask = [.width, .height]
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator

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
        context.coordinator.update(url: url, reloadToken: reloadToken, in: context.coordinator.webView)
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {

        fileprivate var webView: WKWebView?
        private var loadedURL: URL?
        private var lastReloadToken = 0

        func load(_ url: URL, in webView: WKWebView?) {
            guard let webView, loadedURL != url else { return }
            loadedURL = url
            webView.load(URLRequest(url: url))
        }

        func update(url: URL, reloadToken: Int, in webView: WKWebView?) {
            load(url, in: webView)
            guard reloadToken != lastReloadToken, let webView else { return }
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

    private static let mobileScript = """
    (function () {
      var ua = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1";
      Object.defineProperty(navigator, "userAgent", { get: function () { return ua; } });
      Object.defineProperty(navigator, "platform", { get: function () { return "iPhone"; } });
      Object.defineProperty(navigator, "maxTouchPoints", { get: function () { return 5; } });
      function setViewport() {
        var meta = document.querySelector('meta[name="viewport"]');
        if (!meta) {
          meta = document.createElement("meta");
          meta.name = "viewport";
          (document.head || document.documentElement).appendChild(meta);
        }
        meta.content = "width=device-width, initial-scale=1, maximum-scale=1";
      }
      if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", setViewport);
      else setViewport();
      // Twitch injects its own viewport meta after DOMContentLoaded; keep
      // reapplying ours so the phone layout is not replaced by desktop width.
      window.addEventListener("load", setViewport);
      window.setInterval(setViewport, 1500);
    })();
    """
}
