import Foundation

/// How a Drive request proves who's asking: the signed-in Google account
/// (preferred) or the API key (anonymous, public files only).
enum DriveAuth: Equatable, Sendable {
    case bearer(String)
    case apiKey(String)
    case none

    /// Nil when there's nothing usable to send.
    var isUsable: Bool {
        switch self {
        case .bearer(let token): !token.isEmpty
        case .apiKey(let key): !key.isEmpty
        case .none: false
        }
    }

    /// The `key=` query value, only for API-key requests.
    var queryKey: String? {
        if case .apiKey(let key) = self, !key.isEmpty { return key }
        return nil
    }

    /// Request headers: the bundle id (for "iOS apps" key restrictions) and,
    /// when signed in, the bearer token.
    func headers(bundleID: String) -> [String: String] {
        var headers = DriveURLs.headers(bundleID: bundleID)
        if case .bearer(let token) = self, !token.isEmpty {
            headers["Authorization"] = "Bearer \(token)"
        }
        return headers
    }
}
