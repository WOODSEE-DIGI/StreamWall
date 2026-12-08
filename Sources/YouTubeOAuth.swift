import AppKit
import CommonCrypto
import Darwin
import Foundation
import Security

private final class OnceFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var used = false

    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !used else { return false }
        used = true
        return true
    }
}

enum YouTubeAuthError: LocalizedError {
    case cancelled
    case missingCredentials
    case noAuthorizationCode
    case unauthorized
    case invalidResponse
    case callbackServerFailed(Error)

    var errorDescription: String? {
        switch self {
        case .cancelled: "YouTube sign-in was cancelled."
        case .missingCredentials: "Add a Google OAuth client ID in Settings first."
        case .noAuthorizationCode: "Google did not return an authorization code."
        case .unauthorized: "Sign in to YouTube again."
        case .invalidResponse: "YouTube returned an unexpected response."
        case .callbackServerFailed(let error): "Could not start the sign-in callback: \(error.localizedDescription)"
        }
    }
}

/// Owns the one-time Google sign-in and the YouTube Data API calls that list
/// both live broadcasts (including unlisted ones) for the signed-in channel.
@MainActor
final class YouTubeOAuth {
    static let shared = YouTubeOAuth()

    private static let redirectURI = "http://localhost:8766/oauth"
    private static let callbackPort: UInt16 = 8766
    private static let scope = "https://www.googleapis.com/auth/youtube.readonly"
    private static let accessKey = "streamwall.youtube.accessToken"
    private static let refreshKey = "streamwall.youtube.refreshToken"
    private static let secretKey = "streamwall.youtube.clientSecret"
    private static let clientIDKey = "streamwall.youtube.clientID"
    private static let expiryKey = "streamwall.youtube.tokenExpiry"

    static var clientSecretKey: String { secretKey }

    var isSignedIn: Bool { KeychainStore.read(Self.accessKey) != nil }

    private var clientID = ""
    private var clientSecret: String?
    private var codeVerifier = ""

    /// Opens the Google consent page explicitly in Chrome (falling back to the
    /// default browser only if Chrome is unavailable) and captures the code on
    /// a loopback listener. This reuses the user's signed-in Chrome session.
    func signIn(clientID: String, clientSecret: String?) async throws {
        guard !clientID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw YouTubeAuthError.missingCredentials
        }
        self.clientID = clientID
        KeychainStore.write(clientID, for: Self.clientIDKey)
        if let clientSecret {
            KeychainStore.write(clientSecret, for: Self.secretKey)
            self.clientSecret = clientSecret
        } else {
            self.clientSecret = KeychainStore.read(Self.secretKey)
        }
        codeVerifier = Self.randomURLSafe(bytes: 32)
        let challenge = Self.sha256Challenge(codeVerifier)

        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: Self.redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: Self.scope),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "access_type", value: "offline"),
            URLQueryItem(name: "prompt", value: "consent"),
            URLQueryItem(name: "include_granted_scopes", value: "true")
        ]
        guard let url = components.url else { throw YouTubeAuthError.invalidResponse }

        let codeTask = Task { try await Self.waitForAuthorizationCode() }
        try await Task.sleep(for: .milliseconds(250))
        Self.openInChrome(url)

        let code = try await codeTask.value
        var form = [
            "code": code,
            "client_id": clientID,
            "redirect_uri": Self.redirectURI,
            "grant_type": "authorization_code",
            "code_verifier": codeVerifier
        ]
        if let clientSecret { form["client_secret"] = clientSecret }
        let tokens = try await postForm("https://oauth2.googleapis.com/token", form: form)
        try saveTokens(tokens)
    }

    func signOut() {
        KeychainStore.delete(Self.accessKey)
        KeychainStore.delete(Self.refreshKey)
        KeychainStore.delete(Self.expiryKey)
    }

    /// Broadcast IDs (also the public video IDs) currently live for this
    /// channel. Index 0 is the main feed; index 1, if present, is the companion
    /// vertical broadcast.
    static func liveVideoIDs() async throws -> [String] {
        guard let accessToken = KeychainStore.read(accessKey) else {
            throw YouTubeAuthError.unauthorized
        }
        do {
            return try await fetchLiveIDs(accessToken: accessToken)
        } catch YouTubeAuthError.unauthorized {
            let refreshed = try await shared.refreshAccessToken()
            return try await fetchLiveIDs(accessToken: refreshed)
        }
    }

    private static func openInChrome(_ url: URL) {
        let configuration = NSWorkspace.OpenConfiguration()
        if let chrome = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.Chrome") {
            NSWorkspace.shared.open([url], withApplicationAt: chrome, configuration: configuration) { _, error in
                if error != nil { NSWorkspace.shared.open(url) }
            }
        } else {
            NSWorkspace.shared.open(url)
        }
    }

    private static func waitForAuthorizationCode() async throws -> String {
        // Chrome may resolve localhost to ::1 before 127.0.0.1, so bind both.
        let descriptors = [bindCallbackSocket(ipv6: false), bindCallbackSocket(ipv6: true)]
            .compactMap { $0 }
        guard !descriptors.isEmpty else {
            throw YouTubeAuthError.callbackServerFailed(NSError(
                domain: "StreamWall",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Could not bind the localhost callback port."]
            ))
        }

        return try await withCheckedThrowingContinuation { continuation in
            let once = OnceFlag()
            let finish: @Sendable (Result<String, Error>) -> Void = { result in
                guard once.claim() else { return }
                descriptors.forEach { close($0) }
                continuation.resume(with: result)
            }

            Task {
                try? await Task.sleep(for: .seconds(180))
                finish(.failure(YouTubeAuthError.cancelled))
            }

            for descriptor in descriptors {
                DispatchQueue.global().async {
                    let client = accept(descriptor, nil, nil)
                    guard client >= 0 else { return }
                    var buffer = [UInt8](repeating: 0, count: 8192)
                    let count = recv(client, &buffer, buffer.count, 0)
                    let request = String(decoding: buffer[..<max(0, count)], as: UTF8.self)
                    let target = request.split(separator: "\r\n").first?
                        .split(separator: " ").dropFirst().first
                    let code = target.flatMap { URLComponents(string: String($0)) }?
                        .queryItems?.first(where: { $0.name == "code" })?.value
                    let html = "<html><body style='font-family:system-ui;padding:2rem'><h2>Signed in</h2><p>You can close this window and return to StreamWall.</p></body></html>"
                    let response = "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(html.utf8.count)\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n\(html)"
                    let responseData = Data(response.utf8)
                    responseData.withUnsafeBytes { rawBuffer in
                        _ = send(client, rawBuffer.baseAddress, rawBuffer.count, 0)
                    }
                    close(client)
                    finish(code.map { Result.success($0) } ?? .failure(YouTubeAuthError.noAuthorizationCode))
                }
            }
        }
    }

    private static func bindCallbackSocket(ipv6: Bool) -> Int32? {
        let family: Int32 = ipv6 ? AF_INET6 : AF_INET
        let descriptor = socket(family, SOCK_STREAM, 0)
        guard descriptor >= 0 else { return nil }
        var reuse: Int32 = 1
        setsockopt(descriptor, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))

        let result: Int32
        if ipv6 {
            var address = sockaddr_in6()
            address.sin6_family = sa_family_t(AF_INET6)
            address.sin6_port = in_port_t(callbackPort).bigEndian
            address.sin6_addr = in6addr_loopback
            result = withUnsafePointer(to: &address) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { bound in
                    bind(descriptor, bound, socklen_t(MemoryLayout<sockaddr_in6>.size))
                }
            }
        } else {
            var address = sockaddr_in()
            address.sin_family = sa_family_t(AF_INET)
            address.sin_port = in_port_t(callbackPort).bigEndian
            address.sin_addr.s_addr = inet_addr("127.0.0.1")
            result = withUnsafePointer(to: &address) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { bound in
                    bind(descriptor, bound, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }
        guard result == 0, listen(descriptor, 4) == 0 else {
            close(descriptor)
            return nil
        }
        return descriptor
    }

    private static func fetchLiveIDs(accessToken: String) async throws -> [String] {
        guard let url = URL(string:
            "https://www.googleapis.com/youtube/v3/liveBroadcasts?part=snippet%2Cstatus&mine=true&broadcastStatus=live&maxResults=50"
        ) else { throw YouTubeAuthError.invalidResponse }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { throw YouTubeAuthError.unauthorized }
        guard status == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = json["items"] as? [[String: Any]] else {
            throw YouTubeAuthError.invalidResponse
        }
        return items.compactMap { item -> String? in
            guard let status = item["status"] as? [String: Any],
                  status["lifeCycleStatus"] as? String == "live" else { return nil }
            return item["id"] as? String
        }
    }

    private func refreshAccessToken() async throws -> String {
        guard let refreshToken = KeychainStore.read(Self.refreshKey) else {
            throw YouTubeAuthError.unauthorized
        }
        var form = [
            "client_id": clientID.isEmpty ? (KeychainStore.read(Self.clientIDKey) ?? "") : clientID,
            "refresh_token": refreshToken,
            "grant_type": "refresh_token"
        ]
        if let secret = clientSecret ?? KeychainStore.read(Self.secretKey) {
            form["client_secret"] = secret
        }
        let tokens = try await postForm("https://oauth2.googleapis.com/token", form: form)
        try saveTokens(tokens)
        guard let access = tokens["access_token"] as? String else {
            throw YouTubeAuthError.invalidResponse
        }
        return access
    }

    private func saveTokens(_ tokens: [String: Any]) throws {
        guard let access = tokens["access_token"] as? String else {
            throw YouTubeAuthError.invalidResponse
        }
        KeychainStore.write(access, for: Self.accessKey)
        if let refresh = tokens["refresh_token"] as? String {
            KeychainStore.write(refresh, for: Self.refreshKey)
        }
        let expiresIn = tokens["expires_in"] as? Double ?? 3600
        let expiry = Date().addingTimeInterval(expiresIn - 60).timeIntervalSince1970
        KeychainStore.write(String(expiry), for: Self.expiryKey)
    }

    private func postForm(_ urlString: String, form: [String: String]) async throws -> [String: Any] {
        guard let url = URL(string: urlString) else { throw YouTubeAuthError.invalidResponse }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = form.map { key, value in
            "\(Self.urlEncode(key))=\(Self.urlEncode(value))"
        }.joined(separator: "&").data(using: .utf8)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw YouTubeAuthError.invalidResponse
        }
        return json
    }

    private static func urlEncode(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    private static func randomURLSafe(bytes: Int) -> String {
        var bytes = [UInt8](repeating: 0, count: bytes)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func sha256Challenge(_ verifier: String) -> String {
        let digest = verifier.data(using: .utf8).map { Self.sha256($0) } ?? Data()
        return digest.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func sha256(_ data: Data) -> Data {
        var digest = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
        data.withUnsafeBytes { buffer in
            _ = CC_SHA256(buffer.baseAddress, CC_LONG(buffer.count), &digest)
        }
        return Data(digest)
    }
}
