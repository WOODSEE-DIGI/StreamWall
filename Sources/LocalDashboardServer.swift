import Foundation
import Network

/// Serves the bundled dashboard over loopback HTTP.
///
/// Twitch validates the `parent` parameter against the hosting page origin, so
/// `file://` embeds are rejected. A tiny local server gives the WebView a real
/// `localhost` origin while exposing no files to the local network.
final class LocalDashboardServer: @unchecked Sendable {
    static let shared = LocalDashboardServer()

    private let lock = NSLock()
    private let queue = DispatchQueue(label: "com.woodseedigi.streamwall.http", attributes: .concurrent)
    private var listener: NWListener?
    private var connections: [ObjectIdentifier: NWConnection] = [:]
    private var rootURL: URL?
    private var servingPort: UInt16 = 0
    private var pendingStart: CheckedContinuation<UInt16, Error>?

    private init() {}

    func start(rootURL: URL) async throws -> UInt16 {
        let existing = lock.withLock { servingPort }
        if existing != 0 { return existing }

        let parameters = NWParameters.tcp
        // Loopback only: never bind the dashboard to a LAN interface.
        parameters.requiredLocalEndpoint = NWEndpoint.hostPort(
            host: NWEndpoint.Host("127.0.0.1"),
            port: NWEndpoint.Port(rawValue: 0)! // 0 asks the OS for a free port.
        )

        let listener: NWListener
        do {
            listener = try NWListener(using: parameters)
        } catch {
            throw DashboardServerError.couldNotCreateListener(error)
        }

        lock.withLock {
            self.listener = listener
            self.rootURL = rootURL
        }

        return try await withCheckedThrowingContinuation { continuation in
            let accepted = lock.withLock { () -> Bool in
                guard pendingStart == nil else { return false }
                pendingStart = continuation
                return true
            }
            guard accepted else {
                continuation.resume(throwing: DashboardServerError.startAlreadyInProgress)
                return
            }

            listener.stateUpdateHandler = { [weak self] state in
                switch state {
                case .ready:
                    self?.finishStart(port: listener.port?.rawValue ?? 0, error: nil)
                case .failed(let error):
                    self?.finishStart(port: 0, error: error)
                default:
                    break
                }
            }
            listener.newConnectionHandler = { [weak self] connection in
                self?.accept(connection)
            }
            listener.start(queue: queue)
        }
    }

    private func finishStart(port: UInt16, error: Error?) {
        lock.lock()
        let waiter = pendingStart
        pendingStart = nil
        servingPort = port
        lock.unlock()

        if let error {
            waiter?.resume(throwing: DashboardServerError.listenerFailed(error))
        } else {
            waiter?.resume(returning: port)
        }
    }

    private func accept(_ connection: NWConnection) {
        lock.withLock {
            connections[ObjectIdentifier(connection)] = connection
        }

        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .cancelled, .failed:
                self?.remove(connection)
            default:
                break
            }
        }
        connection.start(queue: queue)
        readRequest(from: connection, buffer: Data())
    }

    private func readRequest(from connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16 * 1024) { [weak self] content, _, isComplete, error in
            guard let self else { return }
            if error != nil {
                self.remove(connection)
                return
            }

            var data = buffer
            if let content { data.append(content) }

            guard let headerEnd = data.firstRange(of: Data("\r\n\r\n".utf8)) else {
                if isComplete { self.remove(connection) }
                else { self.readRequest(from: connection, buffer: data) }
                return
            }

            let header = String(decoding: data[..<headerEnd.lowerBound], as: UTF8.self)
            let requestLine = header.split(separator: "\r\n").first ?? ""
            let parts = requestLine.split(separator: " ")
            let method = parts.first.map(String.init) ?? ""
            let path = parts.count > 1 ? String(parts[1]) : "/"

            guard method == "GET" || method == "HEAD" else {
                self.send(status: "405 Method Not Allowed", contentType: nil, body: nil, on: connection)
                return
            }
            self.serve(path: path, headOnly: method == "HEAD", on: connection)
        }
    }

    private func serve(path: String, headOnly: Bool, on connection: NWConnection) {
        guard let root = lock.withLock({ rootURL }) else {
            send(status: "500 Internal Server Error", contentType: nil, body: nil, on: connection)
            return
        }

        let pathOnly = path.split(separator: "?").first.map(String.init) ?? "/"
        let decoded = pathOnly.removingPercentEncoding ?? pathOnly
        let relative = decoded.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let candidate = (relative.isEmpty
            ? root.appendingPathComponent("index.html")
            : root.appendingPathComponent(relative)).standardizedFileURL

        // Block traversal outside the bundled Dashboard directory.
        guard candidate.path.hasPrefix(root.standardizedFileURL.path + "/") else {
            send(status: "403 Forbidden", contentType: nil, body: nil, on: connection)
            return
        }
        guard let body = try? Data(contentsOf: candidate) else {
            send(status: "404 Not Found", contentType: nil, body: nil, on: connection)
            return
        }

        send(
            status: "200 OK",
            contentType: Self.mimeType(for: candidate.pathExtension),
            body: headOnly ? nil : body,
            on: connection
        )
    }

    private func send(status: String, contentType: String?, body: Data?, on connection: NWConnection) {
        var header = "HTTP/1.1 \(status)\r\n"
        if let contentType { header += "Content-Type: \(contentType)\r\n" }
        header += "Content-Length: \(body?.count ?? 0)\r\n"
        header += "Cache-Control: no-store\r\nConnection: close\r\n\r\n"

        var response = Data(header.utf8)
        if let body { response.append(body) }

        connection.send(content: response, completion: .contentProcessed { [weak self] _ in
            self?.remove(connection)
        })
    }

    private func remove(_ connection: NWConnection) {
        lock.withLock {
            connections[ObjectIdentifier(connection)] = nil
        }
        connection.cancel()
    }

    private static func mimeType(for fileExtension: String) -> String {
        switch fileExtension.lowercased() {
        case "html", "htm": "text/html; charset=utf-8"
        case "css": "text/css; charset=utf-8"
        case "js": "application/javascript; charset=utf-8"
        case "json": "application/json; charset=utf-8"
        case "svg": "image/svg+xml"
        case "png": "image/png"
        case "ico": "image/x-icon"
        default: "application/octet-stream"
        }
    }
}
