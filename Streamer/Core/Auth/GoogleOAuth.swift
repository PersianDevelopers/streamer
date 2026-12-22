import CryptoKit
import Foundation

/// The user's own "iOS" OAuth client from Google Cloud. Entered in the app,
/// never built in. Its redirect is the reversed client id, which
/// ASWebAuthenticationSession catches without an Info.plist URL scheme.
struct GoogleOAuthConfig: Equatable, Sendable {
    let clientID: String

    /// Accepts the client ID itself, the "iOS URL scheme" Google Cloud shows
    /// next to it (com.googleusercontent.apps.…), or any text/link containing
    /// either one.
    init?(clientID raw: String) {
        let text = Self.normalize(raw)
        let forward = #"[0-9]+-[a-z0-9]+\.apps\.googleusercontent\.com"#
        let reversed = #"com\.googleusercontent\.apps\.([0-9]+-[a-z0-9]+)"#
        if let range = text.range(of: forward, options: .regularExpression) {
            clientID = String(text[range])
        } else if let match = text.firstMatch(of: try! Regex(reversed)),
                  let prefix = match.output[1].substring {
            clientID = "\(prefix).apps.googleusercontent.com"
        } else {
            return nil
        }
    }

    /// Copying on a phone can turn "-" into a look-alike dash or slip in
    /// invisible spaces; undo that before looking for the ID.
    private static func normalize(_ raw: String) -> String {
        var text = raw.lowercased()
        for dash in ["\u{2010}", "\u{2011}", "\u{2012}", "\u{2013}", "\u{2014}", "\u{2015}", "\u{2212}", "\u{FE63}", "\u{FF0D}"] {
            text = text.replacingOccurrences(of: dash, with: "-")
        }
        // Spaces around "-" and "." inside the ID (line wraps, NBSP, zero-width).
        text = text.replacingOccurrences(of: "[\u{200B}\u{200C}\u{200D}\u{2060}\u{FEFF}]", with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\s*([-.])\s*"#, with: "$1", options: .regularExpression)
        return text
    }

    /// `123-abc.apps.googleusercontent.com` → `com.googleusercontent.apps.123-abc`
    var callbackScheme: String {
        let prefix = clientID.dropLast(".apps.googleusercontent.com".count)
        return "com.googleusercontent.apps.\(prefix)"
    }

    var redirectURI: String { "\(callbackScheme):/oauthredirect" }
}

/// Proof Key for Code Exchange (RFC 7636): lets a phone app sign in without a
/// client secret.
enum PKCE {
    static func makeVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 48)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return base64URL(Data(bytes))
    }

    static func challenge(for verifier: String) -> String {
        base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

struct TokenSet: Equatable, Sendable {
    var accessToken: String
    var expiresAt: Date
    var refreshToken: String?
}

/// Google's OAuth endpoints: build the consent URL, swap the code for tokens,
/// refresh and revoke.
struct GoogleOAuth: Sendable {
    static let scope = "https://www.googleapis.com/auth/drive.readonly"

    private let http: HTTPClient
    private let now: @Sendable () -> Date

    init(http: HTTPClient, now: @escaping @Sendable () -> Date = { Date() }) {
        self.http = http
        self.now = now
    }

    static func authorizationURL(config: GoogleOAuthConfig, challenge: String, state: String) -> URL {
        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: config.clientID),
            URLQueryItem(name: "redirect_uri", value: config.redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: scope),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
        ]
        return components.url!
    }

    /// The authorization code, or nil when the user cancelled/denied or the
    /// state doesn't match what we sent.
    static func code(from callback: URL, expectedState: String) -> String? {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard items.first(where: { $0.name == "state" })?.value == expectedState,
              items.first(where: { $0.name == "error" }) == nil else { return nil }
        return items.first(where: { $0.name == "code" })?.value
    }

    func exchange(code: String, verifier: String, config: GoogleOAuthConfig) async throws -> TokenSet {
        try await token([
            "grant_type": "authorization_code",
            "code": code,
            "code_verifier": verifier,
            "client_id": config.clientID,
            "redirect_uri": config.redirectURI,
        ], keepingRefreshToken: nil)
    }

    func refresh(refreshToken: String, config: GoogleOAuthConfig) async throws -> TokenSet {
        try await token([
            "grant_type": "refresh_token",
            "refresh_token": refreshToken,
            "client_id": config.clientID,
        ], keepingRefreshToken: refreshToken)
    }

    /// Best effort: the local sign-out happens either way.
    func revoke(token: String) async {
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/revoke")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Self.formBody(["token": token])
        _ = try? await http.send(request)
    }

    private struct TokenResponse: Decodable {
        let access_token: String
        let expires_in: Double
        let refresh_token: String?
    }

    private func token(_ form: [String: String], keepingRefreshToken: String?) async throws -> TokenSet {
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Self.formBody(form)

        let (data, response) = try await http.send(request)
        guard (200..<300).contains(response.statusCode) else {
            // invalid_grant: the refresh token was revoked or expired.
            throw response.statusCode == 400 || response.statusCode == 401
                ? DriveError.signInExpired
                : DriveError.http(response.statusCode)
        }
        guard let decoded = try? JSONDecoder().decode(TokenResponse.self, from: data) else {
            throw DriveError.decoding
        }
        return TokenSet(accessToken: decoded.access_token,
                        expiresAt: now().addingTimeInterval(decoded.expires_in),
                        refreshToken: decoded.refresh_token ?? keepingRefreshToken)
    }

    private static func formBody(_ form: [String: String]) -> Data {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return Data(form.sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")" }
            .joined(separator: "&")
            .utf8)
    }
}
