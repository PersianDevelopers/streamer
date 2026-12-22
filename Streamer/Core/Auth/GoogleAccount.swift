import Foundation
import Observation

let appBundleID: String = Bundle.main.bundleIdentifier ?? ""

/// The signed-in Google account. The OAuth client id and refresh token live
/// in the Keychain; the short-lived access token only in memory.
@MainActor
@Observable
final class GoogleAccount {
    private static let clientIDAccount = "googleClientID"
    private static let refreshTokenAccount = "googleRefreshToken"

    private let store: SecretStore
    private let oauth: GoogleOAuth
    @ObservationIgnored nonisolated private let cache = TokenCache()

    private(set) var clientID: String
    private(set) var isSignedIn: Bool
    private var pending: (verifier: String, state: String, config: GoogleOAuthConfig)?
    private var refreshTask: Task<Bool, Never>?

    init(store: SecretStore, oauth: GoogleOAuth) {
        self.store = store
        self.oauth = oauth
        clientID = store.string(for: Self.clientIDAccount) ?? ""
        isSignedIn = store.string(for: Self.refreshTokenAccount) != nil
    }

    var config: GoogleOAuthConfig? { GoogleOAuthConfig(clientID: clientID) }

    /// The current access token for request headers, if signed in and fresh.
    nonisolated func accessToken() -> String? { cache.validToken() }

    /// A token good for at least another minute, renewing it first if needed.
    /// Nil when signed out or Google refused the renewal.
    nonisolated func freshToken() async -> String? {
        if let token = cache.validToken(margin: 60) { return token }
        _ = await refreshIfNeeded(force: true)
        return cache.validToken()
    }

    // MARK: - Sign in / out

    func saveClientID(_ raw: String) throws {
        guard let config = GoogleOAuthConfig(clientID: raw) else { throw InvalidClientID() }
        if config.clientID != clientID {
            signOutLocally()
            try store.set(config.clientID, for: Self.clientIDAccount)
            clientID = config.clientID
        }
    }

    /// Step 1: the consent page URL and the scheme its redirect uses.
    func beginSignIn() -> (url: URL, callbackScheme: String)? {
        guard let config else { return nil }
        let verifier = PKCE.makeVerifier()
        let state = UUID().uuidString
        pending = (verifier, state, config)
        let url = GoogleOAuth.authorizationURL(config: config, challenge: PKCE.challenge(for: verifier),
                                               state: state)
        return (url, config.callbackScheme)
    }

    /// Step 2: the redirect came back; swap its code for tokens.
    func completeSignIn(callback: URL) async throws {
        guard let pending, let code = GoogleOAuth.code(from: callback, expectedState: pending.state) else {
            throw DriveError.signInExpired
        }
        self.pending = nil
        let tokens = try await oauth.exchange(code: code, verifier: pending.verifier, config: pending.config)
        guard let refresh = tokens.refreshToken else { throw DriveError.signInExpired }
        try store.set(refresh, for: Self.refreshTokenAccount)
        cache.set(tokens)
        isSignedIn = true
    }

    func signOut() async {
        let token = store.string(for: Self.refreshTokenAccount)
        signOutLocally()
        if let token { await oauth.revoke(token: token) }
    }

    private func signOutLocally() {
        try? store.delete(Self.refreshTokenAccount)
        cache.clear()
        isSignedIn = false
    }

    // MARK: - Keeping the access token fresh

    /// Gets a new access token when the current one has under 5 minutes left.
    /// Returns false when signed out or Google refused (sign in again).
    @discardableResult
    func refreshIfNeeded(force: Bool = false) async -> Bool {
        guard isSignedIn else { return false }
        if !force, cache.validToken(margin: 300) != nil { return true }
        if let refreshTask { return await refreshTask.value }
        let task = Task { await refresh() }
        refreshTask = task
        let ok = await task.value
        refreshTask = nil
        return ok
    }

    private func refresh() async -> Bool {
        guard let config, let refreshToken = store.string(for: Self.refreshTokenAccount) else { return false }
        do {
            let tokens = try await oauth.refresh(refreshToken: refreshToken, config: config)
            cache.set(tokens)
            return true
        } catch DriveError.signInExpired {
            signOutLocally()
            return false
        } catch {
            return false   // offline etc.: keep the sign-in, try later
        }
    }

    /// Seconds until the token should be refreshed (for a background loop).
    var secondsUntilRefresh: TimeInterval {
        max(30, (cache.expiry?.timeIntervalSinceNow ?? 0) - 300)
    }
}

struct InvalidClientID: Error {}

/// Thread-safe holder for the access token, read from any thread when a
/// request or AVPlayer item is built.
final class TokenCache: @unchecked Sendable {
    private let lock = NSLock()
    private var tokens: TokenSet?

    func set(_ tokens: TokenSet) { lock.withLock { self.tokens = tokens } }
    func clear() { lock.withLock { tokens = nil } }

    var expiry: Date? { lock.withLock { tokens?.expiresAt } }

    func validToken(margin: TimeInterval = 30) -> String? {
        lock.withLock {
            guard let tokens, tokens.expiresAt.timeIntervalSinceNow > margin else { return nil }
            return tokens.accessToken
        }
    }
}
