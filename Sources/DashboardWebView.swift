import AppKit
import SwiftUI
import WebKit

struct DashboardWebView: NSViewRepresentable {
    let url: URL
    let configurationScript: String
    @Binding var paneRects: [String: PaneRect]
    let onTwitchLogin: () -> Void
    let reloadFeed: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.userContentController.addUserScript(
            WKUserScript(
                source: configurationScript,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: true
            )
        )
        configuration.userContentController.add(context.coordinator, name: "streamwall")

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.autoresizingMask = [.width, .height]
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        context.coordinator.paneRects = $paneRects
        context.coordinator.onTwitchLogin = onTwitchLogin
        context.coordinator.reloadFeed = reloadFeed
        context.coordinator.load(url, in: webView)
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.load(url, in: webView)
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        private var loadedURL: URL?
        var paneRects: Binding<[String: PaneRect]>?
        var onTwitchLogin: (() -> Void)?
        var reloadFeed: ((String) -> Void)?

        func load(_ url: URL, in webView: WKWebView) {
            guard loadedURL != url else { return }
            loadedURL = url
            webView.load(URLRequest(url: url))
        }

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if let url = navigationAction.request.url {
                Task { @MainActor in NSWorkspace.shared.open(url) }
            }
            return nil
        }

        func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {
            guard message.name == "streamwall",
                  let payload = message.body as? [String: Any] else { return }

            if payload["type"] as? String == "paneRects",
               let rawRects = payload["rects"] as? [String: Any],
               let data = try? JSONSerialization.data(withJSONObject: rawRects),
               let rects = try? JSONDecoder().decode([String: PaneRect].self, from: data) {
                Task { @MainActor in
                    paneRects?.wrappedValue = rects
                }
                return
            }

            if payload["type"] as? String == "reloadFeed",
               let feedID = payload["feed"] as? String {
                Task { @MainActor in
                    reloadFeed?(feedID)
                }
                return
            }

            if payload["type"] as? String == "twitchLogin" {
                Task { @MainActor in
                    onTwitchLogin?()
                }
            }
        }
    }
}
