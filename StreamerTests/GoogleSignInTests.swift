import Foundation
import Testing
@testable import Streamer

struct GoogleOAuthTests {
    private let config = GoogleOAuthConfig(clientID: "123-abc.apps.googleusercontent.com")!

    @Test func redirectUsesReversedClientID() {
        #expect(config.callbackScheme == "com.googleusercontent.apps.123-abc")
        #expect(config.redirectURI == "com.googleusercontent.apps.123-abc:/oauthredirect")
    }

    @Test func acceptsTheIOSURLSchemeForm() {
        #expect(GoogleOAuthConfig(clientID: "com.googleusercontent.apps.123-abc")?.clientID
                == "123-abc.apps.googleusercontent.com")
    }

    @Test func findsTheClientIDInsidePastedText() {
        let pasted = "Client ID\n 123456-x9y8z7.apps.googleusercontent.com \nCreation date"
        #expect(GoogleOAuthConfig(clientID: pasted)?.clientID == "123456-x9y8z7.apps.googleusercontent.com")
        let link = "https://console.cloud.google.com/auth/clients/123456-x9y8z7.apps.googleusercontent.com?project=p"
        #expect(GoogleOAuthConfig(clientID: link)?.clientID == "123456-x9y8z7.apps.googleusercontent.com")
    }

    @Test func toleratesLookAlikeDashesAndHiddenSpaces() {
        let expected = "123456-x9y8z7.apps.googleusercontent.com"
        for dash in ["\u{2010}", "\u{2011}", "\u{2013}", "\u{2014}", "\u{2212}"] {
            #expect(GoogleOAuthConfig(clientID: "123456\(dash)x9y8z7.apps.googleusercontent.com")?.clientID == expected)
        }
        #expect(GoogleOAuthConfig(clientID: "123456-x9y8z7\u{200B}.apps.googleusercontent.com\u{00A0}")?.clientID == expected)
        #expect(GoogleOAuthConfig(clientID: "123456 - x9y8z7.apps. googleusercontent.com")?.clientID == expected)
    }

    @Test func rejectsSomethingThatIsNotAnIOSClientID() {
        #expect(GoogleOAuthConfig(clientID: "AIzaSyNotAClientID") == nil)
        #expect(GoogleOAuthConfig(clientID: "  ") == nil)
    }

    /// RFC 7636 appendix B test vector.
    @Test func pkceChallengeMatchesRFC() {
        #expect(PKCE.challenge(for: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
                == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    }

    @Test func verifierIsURLSafeAndLongEnough() {
        let verifier = PKCE.makeVerifier()
        #expect((43...128).contains(verifier.count))
        #expect(verifier.allSatisfy { $0.isLetter || $0.isNumber || "-._~".contains($0) })
    }

    @Test func authorizationURLAsksForReadOnlyDriveWithPKCE() throws {
        let url = GoogleOAuth.authorizationURL(config: config, challenge: "CH", state: "S")
        let items = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        let query = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
        #expect(url.host == "accounts.google.com")
        #expect(query["client_id"] == config.clientID)
        #expect(query["redirect_uri"] == config.redirectURI)
        #expect(query["response_type"] == "code")
        #expect(query["scope"] == "https://www.googleapis.com/auth/drive.readonly")
        #expect(query["code_challenge"] == "CH")
        #expect(query["code_challenge_method"] == "S256")
        #expect(query["state"] == "S")
    }

    @Test func callbackGivesCodeOnlyWhenStateMatches() {
        let ok = URL(string: "com.googleusercontent.apps.123-abc:/oauthredirect?state=S&code=C1")!
        #expect(GoogleOAuth.code(from: ok, expectedState: "S") == "C1")
        #expect(GoogleOAuth.code(from: ok, expectedState: "OTHER") == nil)
        let denied = URL(string: "com.googleusercontent.apps.123-abc:/oauthredirect?state=S&error=access_denied")!
        #expect(GoogleOAuth.code(from: denied, expectedState: "S") == nil)
    }

    @Test func exchangeSendsVerifierAndParsesTokens() async throws {
        let http = FakeHTTPClient([(200, #"{"access_token":"AT","expires_in":3599,"refresh_token":"RT","token_type":"Bearer"}"#)])
        let now = Date(timeIntervalSince1970: 1000)
        let tokens = try await GoogleOAuth(http: http, now: { now })
            .exchange(code: "C1", verifier: "V", config: config)
        #expect(tokens.accessToken == "AT")
        #expect(tokens.refreshToken == "RT")
        #expect(tokens.expiresAt == now.addingTimeInterval(3599))
        let body = String(decoding: http.requests[0].httpBody ?? Data(), as: UTF8.self)
        #expect(body.contains("grant_type=authorization_code"))
        #expect(body.contains("code_verifier=V"))
        #expect(body.contains("code=C1"))
        #expect(http.requests[0].url?.absoluteString == "https://oauth2.googleapis.com/token")
    }

    @Test func refreshKeepsOldRefreshTokenWhenNoneReturned() async throws {
        let http = FakeHTTPClient([(200, #"{"access_token":"AT2","expires_in":3600}"#)])
        let tokens = try await GoogleOAuth(http: http).refresh(refreshToken: "RT", config: config)
        #expect(tokens.accessToken == "AT2")
        #expect(tokens.refreshToken == "RT")
        #expect(String(decoding: http.requests[0].httpBody ?? Data(), as: UTF8.self).contains("grant_type=refresh_token"))
    }

    @Test func revokedRefreshTokenMeansSignInAgain() async {
        let http = FakeHTTPClient([(400, #"{"error":"invalid_grant"}"#)])
        await #expect(throws: DriveError.signInExpired) {
            _ = try await GoogleOAuth(http: http).refresh(refreshToken: "RT", config: config)
        }
    }
}

struct DriveAuthTests {
    @Test func signedInRequestsUseBearerAndNoKey() async throws {
        let http = FakeHTTPClient([(200, #"{"files":[]}"#)])
        _ = try await DriveClient(auth: { .bearer("AT") }, bundleID: "b", http: http, sleep: { _ in })
            .children(of: "F", resourceKey: nil)
        let request = http.requests[0]
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer AT")
        let names = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems?.map(\.name) ?? []
        #expect(!names.contains("key"), "query: \(names)")
    }

    @Test func expiredTokenIsReported() async {
        let http = FakeHTTPClient([(401, #"{"error":{"code":401}}"#)])
        await #expect(throws: DriveError.signInExpired) {
            _ = try await DriveClient(auth: { .bearer("AT") }, bundleID: "b", http: http, sleep: { _ in })
                .children(of: "F", resourceKey: nil)
        }
    }

    @Test func noCredentialsAtAllIsInvalidKey() async {
        let http = FakeHTTPClient([])
        await #expect(throws: DriveError.invalidAPIKey) {
            _ = try await DriveClient(auth: { .none }, bundleID: "b", http: http, sleep: { _ in })
                .children(of: "F", resourceKey: nil)
        }
    }

    @Test func streamingSourceCarriesBearerHeader() {
        let resolver = TrackURLResolver(auth: { .bearer("AT") }, bundleID: "com.x", localURL: { _ in nil })
        let source = resolver.source(for: Track.fixture(id: "F1"))
        #expect(source.headers["Authorization"] == "Bearer AT")
        #expect(source.url.absoluteString == "https://www.googleapis.com/drive/v3/files/F1?alt=media&supportsAllDrives=true")
    }
}
