import AppKit
import Foundation
import WebKit

extension Notification.Name {
    static let streamwallTwitchAuthFinished = Notification.Name("streamwall.twitch.authFinished")
}

/// A separate Twitch sign-in window. It shares the app's default website data
/// store, so the desktop and mobile panes see the session after sign-in.
@MainActor
final class TwitchAuthPopout {
    static let shared = TwitchAuthPopout()

    private var window: NSWindow?
    private var webView: WKWebView?
    private var delegate: AuthUIDelegate?
    private var closeObserver: NSObjectProtocol?

    func open(url: URL? = nil) {
        if let window, window.isVisible {
            window.orderFrontRegardless()
            return
        }

        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        present(WKWebView(frame: .zero, configuration: configuration), url: url)
    }

    /// Presents a popup created by a Twitch pane with WebKit's own configuration.
    func present(_ popup: WKWebView, url: URL?) {
        let frame = NSRect(x: 0, y: 0, width: 560, height: 760)
        popup.frame = frame
        popup.autoresizingMask = [.width, .height]

        let delegate = AuthUIDelegate { [weak self] in
            Task { @MainActor in self?.window?.close() }
        }
        popup.uiDelegate = delegate
        self.delegate = delegate
        self.webView = popup

        let window = NSWindow(
            contentRect: frame,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Twitch Sign In"
        window.contentView = popup
        window.center()
        window.makeKeyAndOrderFront(nil)
        self.window = window

        closeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if let observer = self.closeObserver {
                    NotificationCenter.default.removeObserver(observer)
                }
                self.closeObserver = nil
                self.window = nil
                self.webView = nil
                self.delegate = nil
                NotificationCenter.default.post(name: .streamwallTwitchAuthFinished, object: nil)
            }
        }

        if let url {
            popup.load(URLRequest(url: url))
        }
    }

    private final class AuthUIDelegate: NSObject, WKUIDelegate {
        private let onClose: () -> Void

        init(onClose: @escaping () -> Void) {
            self.onClose = onClose
            super.init()
        }

        func webViewDidClose(_ webView: WKWebView) {
            onClose()
        }
    }
}
