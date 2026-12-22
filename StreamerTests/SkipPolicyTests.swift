import Testing

@testable import Streamer

struct SkipPolicyTests {
    @Test func firstFailureRetries() {
        var policy = SkipPolicy()
        #expect(policy.onFailure(trackID: "a") == .retry)
        #expect(policy.consecutiveFailures == 0)
    }

    @Test func secondFailureSkips() {
        var policy = SkipPolicy()
        _ = policy.onFailure(trackID: "a")
        #expect(policy.onFailure(trackID: "a") == .skip)
        #expect(policy.consecutiveFailures == 1)
    }

    @Test func threeTracksFailingStops() {
        var policy = SkipPolicy()
        _ = policy.onFailure(trackID: "a")   // retry
        #expect(policy.onFailure(trackID: "a") == .skip)   // consec 1
        _ = policy.onFailure(trackID: "b")   // retry
        #expect(policy.onFailure(trackID: "b") == .skip)   // consec 2
        _ = policy.onFailure(trackID: "c")   // retry
        #expect(policy.onFailure(trackID: "c") == .stop)   // consec 3
    }

    @Test func successResetsCounter() {
        var policy = SkipPolicy()
        _ = policy.onFailure(trackID: "a")
        _ = policy.onFailure(trackID: "a")
        policy.onSuccess()
        #expect(policy.consecutiveFailures == 0)
        #expect(policy.onFailure(trackID: "a") == .skip)
    }
}
struct SkipPolicyBlockTests {
    /// Skipping through the playlist during a Google block only makes it worse.
    @Test func blockedDownloadsStopInsteadOfSkipping() {
        var policy = SkipPolicy()
        #expect(policy.onFailure(trackID: "a", cause: .temporarilyBlocked) == .stop)
        #expect(policy.onFailure(trackID: "b", cause: .signInExpired) == .stop)
        #expect(policy.onFailure(trackID: "c", cause: .network) == .stop)
    }

    @Test func unknownCauseKeepsRetryThenSkip() {
        var policy = SkipPolicy()
        #expect(policy.onFailure(trackID: "a", cause: nil) == .retry)
        #expect(policy.onFailure(trackID: "a", cause: nil) == .skip)
    }
}
