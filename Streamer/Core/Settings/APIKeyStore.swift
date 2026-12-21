import Foundation
import Observation

/// Reads the app's bundle identifier once; used on every Drive request
/// so an "iOS apps" key restriction works.
let appBundleID: String = Bundle.main.bundleIdentifier ?? ""

@MainActor
@Observable
final class APIKeyStore {
    private let account = "driveAPIKey"
    private let store: SecretStore
    private(set) var apiKey: String

    var hasKey: Bool { !apiKey.isEmpty }

    init(store: SecretStore) {
        self.store = store
        self.apiKey = store.string(for: account) ?? ""
    }

    /// Trims whitespace and newlines. An empty result behaves like `remove()`.
    func save(_ key: String) throws {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            try remove()
        } else {
            try store.set(trimmed, for: account)
            apiKey = trimmed
        }
    }

    func remove() throws {
        try store.delete(account)
        apiKey = ""
    }

    /// Thread-safe read for the networking layer, off the main actor.
    nonisolated func current() -> String {
        store.string(for: account) ?? ""
    }

    nonisolated static func looksValid(_ key: String) -> Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count == 39, trimmed.hasPrefix("AIza") else { return false }
        return trimmed.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
    }
}