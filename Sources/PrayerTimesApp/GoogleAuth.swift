import AppKit
import CryptoKit
import Foundation
import Network
import Security

/// OAuth client of type "Desktop app", read from the bundled GoogleOAuth.plist
/// (gitignored; see Resources/GoogleOAuth.example.plist and the README).
struct GoogleOAuthConfig {
    let clientID: String
    let clientSecret: String

    static func load() -> GoogleOAuthConfig? {
        guard let url = Bundle.main.url(forResource: "GoogleOAuth", withExtension: "plist"),
              let dict = NSDictionary(contentsOf: url),
              let id = dict["ClientID"] as? String, !id.isEmpty, !id.hasPrefix("YOUR_"),
              let secret = dict["ClientSecret"] as? String
        else { return nil }
        return GoogleOAuthConfig(clientID: id, clientSecret: secret)
    }
}

enum GoogleAuthError: LocalizedError {
    case notConfigured
    case notConnected
    case denied(String)
    case missingScope
    case timedOut
    case badResponse(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "Google sign-in isn't configured (missing GoogleOAuth.plist)."
        case .notConnected: return "Google account not connected."
        case .denied(let reason): return "Google sign-in failed: \(reason)."
        case .missingScope: return "Calendar access wasn't granted. Connect again and allow calendar events."
        case .timedOut: return "Google sign-in timed out."
        case .badResponse(let detail): return "Unexpected response from Google: \(detail)"
        }
    }
}

/// Google sign-in with the loopback redirect + PKCE flow recommended for desktop
/// apps. The refresh token lives in the Keychain; access tokens only in memory.
@MainActor
final class GoogleAuth: ObservableObject {
    static let scope = "https://www.googleapis.com/auth/calendar.events"

    @Published private(set) var isConnected: Bool
    @Published private(set) var isConnecting = false

    let config: GoogleOAuthConfig?
    private var accessToken: String?
    private var accessTokenExpiry = Date.distantPast
    private var loopback: LoopbackServer?

    init() {
        config = GoogleOAuthConfig.load()
        isConnected = Keychain.read() != nil
    }

    // MARK: Sign-in

    func connect() async throws {
        guard let config else { throw GoogleAuthError.notConfigured }
        loopback?.cancel()
        let server = try LoopbackServer()
        loopback = server
        isConnecting = true
        defer {
            isConnecting = false
            if loopback === server { loopback = nil }
        }

        let port = try await server.start()
        let redirectURI = "http://127.0.0.1:\(port)"
        let verifier = Self.randomURLSafe(bytes: 32)
        let state = Self.randomURLSafe(bytes: 16)

        var auth = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        auth.queryItems = [
            .init(name: "client_id", value: config.clientID),
            .init(name: "redirect_uri", value: redirectURI),
            .init(name: "response_type", value: "code"),
            .init(name: "scope", value: Self.scope),
            .init(name: "code_challenge", value: Self.challenge(for: verifier)),
            .init(name: "code_challenge_method", value: "S256"),
            .init(name: "state", value: state),
            .init(name: "access_type", value: "offline"),
            .init(name: "prompt", value: "consent"),
        ]
        NSWorkspace.shared.open(auth.url!)

        let params = try await server.waitForRedirect()
        if let error = params["error"] { throw GoogleAuthError.denied(error) }
        guard params["state"] == state, let code = params["code"] else {
            throw GoogleAuthError.denied("invalid redirect")
        }

        let token = try await tokenRequest([
            "code": code,
            "client_id": config.clientID,
            "client_secret": config.clientSecret,
            "redirect_uri": redirectURI,
            "grant_type": "authorization_code",
            "code_verifier": verifier,
        ])
        // Google's granular consent lets the user untick calendar access.
        guard token.scope?.split(separator: " ").contains(Substring(Self.scope)) ?? true else {
            throw GoogleAuthError.missingScope
        }
        guard let refresh = token.refresh_token else {
            throw GoogleAuthError.badResponse("no refresh token")
        }
        Keychain.save(refresh)
        store(token)
        NSApp.activate(ignoringOtherApps: true)
        isConnected = true
    }

    /// Revokes the grant and forgets the tokens.
    func disconnect() async {
        loopback?.cancel()
        if let refresh = Keychain.read() {
            var req = URLRequest(url: URL(string: "https://oauth2.googleapis.com/revoke")!)
            req.httpMethod = "POST"
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            req.httpBody = Self.formBody(["token": refresh])
            _ = try? await URLSession.shared.data(for: req)
        }
        forget()
    }

    // MARK: Tokens

    func validAccessToken() async throws -> String {
        if let accessToken, accessTokenExpiry > Date().addingTimeInterval(60) { return accessToken }
        guard let config else { throw GoogleAuthError.notConfigured }
        guard let refresh = Keychain.read() else {
            isConnected = false
            throw GoogleAuthError.notConnected
        }
        do {
            let token = try await tokenRequest([
                "refresh_token": refresh,
                "client_id": config.clientID,
                "client_secret": config.clientSecret,
                "grant_type": "refresh_token",
            ])
            store(token)
            return token.access_token
        } catch GoogleAuthError.denied(let reason) where reason == "invalid_grant" {
            // Revoked from the Google account, or expired (app left in "Testing" mode).
            forget()
            throw GoogleAuthError.notConnected
        }
    }

    /// Call after a 401 so the next request refreshes the token.
    func invalidateAccessToken() {
        accessToken = nil
    }

    private func store(_ token: TokenResponse) {
        accessToken = token.access_token
        accessTokenExpiry = Date().addingTimeInterval(TimeInterval(token.expires_in ?? 3600))
    }

    private func forget() {
        Keychain.delete()
        accessToken = nil
        accessTokenExpiry = .distantPast
        isConnected = false
    }

    private struct TokenResponse: Decodable {
        let access_token: String
        let expires_in: Int?
        let refresh_token: String?
        let scope: String?
    }

    private struct TokenError: Decodable {
        let error: String
        let error_description: String?
    }

    private func tokenRequest(_ fields: [String: String]) async throws -> TokenResponse {
        var req = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = Self.formBody(fields)
        let (data, response) = try await URLSession.shared.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            if let err = try? JSONDecoder().decode(TokenError.self, from: data) {
                throw GoogleAuthError.denied(err.error)
            }
            throw GoogleAuthError.badResponse("HTTP \(status)")
        }
        do {
            return try JSONDecoder().decode(TokenResponse.self, from: data)
        } catch {
            throw GoogleAuthError.badResponse("token")
        }
    }

    // MARK: Helpers

    private static func formBody(_ fields: [String: String]) -> Data {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return fields.map { key, value in
            "\(key)=\(value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value)"
        }
        .joined(separator: "&")
        .data(using: .utf8)!
    }

    private static func randomURLSafe(bytes count: Int) -> String {
        var bytes = [UInt8](repeating: 0, count: count)
        _ = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        return base64URL(Data(bytes))
    }

    private static func challenge(for verifier: String) -> String {
        base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

// MARK: - Keychain

/// Stores the Google refresh token as a generic password.
private enum Keychain {
    private static let service = "local.prayertimes.app.google"
    private static let account = "refresh-token"

    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    static func save(_ token: String) {
        delete()
        var item = query
        item[kSecValueData as String] = Data(token.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let status = SecItemAdd(item as CFDictionary, nil)
        if status != errSecSuccess { NSLog("PrayerTimes: Keychain save failed (\(status))") }
    }

    static func read() -> String? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete() {
        SecItemDelete(query as CFDictionary)
    }
}

// MARK: - Loopback redirect server

/// Minimal HTTP listener on 127.0.0.1 that catches Google's redirect after consent.
private final class LoopbackServer {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "local.prayertimes.oauth")
    // Accessed on `queue` only.
    private var continuation: CheckedContinuation<[String: String], Error>?
    private var result: Result<[String: String], Error>?
    private var startContinuation: CheckedContinuation<UInt16, Error>?

    init() throws {
        let params = NWParameters.tcp
        params.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        listener = try NWListener(using: params)
    }

    /// Starts listening and returns the port chosen by the system.
    func start() async throws -> UInt16 {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<UInt16, Error>) in
            startContinuation = cont
            // Handlers run on `queue`.
            listener.stateUpdateHandler = { [weak self] state in
                guard let self, let cont = self.startContinuation else { return }
                switch state {
                case .ready:
                    self.startContinuation = nil
                    cont.resume(returning: self.listener.port?.rawValue ?? 0)
                case .failed(let error):
                    self.startContinuation = nil
                    cont.resume(throwing: error)
                case .cancelled:
                    self.startContinuation = nil
                    cont.resume(throwing: CancellationError())
                default:
                    break
                }
            }
            listener.newConnectionHandler = { [weak self] connection in self?.handle(connection) }
            listener.start(queue: queue)
            // Give up if the user never finishes in the browser.
            queue.asyncAfter(deadline: .now() + 300) { [weak self] in
                self?.finish(.failure(GoogleAuthError.timedOut))
            }
        }
    }

    /// Query parameters of the redirect (`code` and `state`, or `error`).
    func waitForRedirect() async throws -> [String: String] {
        try await withCheckedThrowingContinuation { cont in
            queue.async {
                if let result = self.result {
                    cont.resume(with: result)
                } else {
                    self.continuation = cont
                }
            }
        }
    }

    func cancel() {
        queue.async { self.finish(.failure(CancellationError())) }
    }

    private func handle(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, _, _ in
            guard let self else { return }
            let request = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            // "GET /?code=...&state=... HTTP/1.1"
            let path = request.split(separator: " ").dropFirst().first.map(String.init) ?? "/"
            let items = URLComponents(string: "http://127.0.0.1\(path)")?.queryItems ?? []
            var params: [String: String] = [:]
            for item in items { params[item.name] = item.value ?? "" }

            guard params["code"] != nil || params["error"] != nil else {
                // e.g. /favicon.ico
                self.respond(connection, status: "404 Not Found", body: "")
                return
            }
            let ok = params["code"] != nil
            self.respond(connection, status: "200 OK", body: """
                <html><body style="font-family:-apple-system;text-align:center;margin-top:20vh">
                <h2>\(ok ? "Prayer Times is connected to Google Calendar." : "Sign-in was cancelled.")</h2>
                <p>You can close this tab.</p></body></html>
                """)
            self.finish(.success(params))
        }
    }

    private func respond(_ connection: NWConnection, status: String, body: String) {
        let bytes = Data(body.utf8)
        let head = "HTTP/1.1 \(status)\r\nContent-Type: text/html; charset=utf-8\r\n"
            + "Content-Length: \(bytes.count)\r\nConnection: close\r\n\r\n"
        connection.send(content: Data(head.utf8) + bytes, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    /// Called on `queue`.
    private func finish(_ outcome: Result<[String: String], Error>) {
        guard result == nil else { return }
        result = outcome
        listener.cancel()
        continuation?.resume(with: outcome)
        continuation = nil
    }
}
