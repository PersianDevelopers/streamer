import Foundation

/// Decides whether a failing track should be retried, skipped, or stop playback.
/// First failure per track → retry (could be transient); second → skip and count
/// toward `maxConsecutiveFailures`; three consecutive failures → stop.
struct SkipPolicy {
    enum Decision { case retry, skip, stop }

    static let maxConsecutiveFailures = 3

    private(set) var consecutiveFailures = 0
    private(set) var retried: Set<String> = []

    mutating func onFailure(trackID: String) -> Decision {
        if !retried.contains(trackID) {
            retried.insert(trackID)
            return .retry
        }
        consecutiveFailures += 1
        return consecutiveFailures >= Self.maxConsecutiveFailures ? .stop : .skip
    }

    mutating func onSuccess() {
        consecutiveFailures = 0
    }
}