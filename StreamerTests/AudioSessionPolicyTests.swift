import AVFoundation
import Testing

@testable import Streamer

struct AudioSessionPolicyTests {
    @Test func interruptionBeganPauses() {
        #expect(AudioSessionPolicy.onInterruptionBegan() == .pause)
    }

    @Test func interruptionEndedResumesOnlyWhenAllowed() {
        #expect(AudioSessionPolicy.onInterruptionEnded(shouldResume: true, wasPlaying: true) == .resume)
        #expect(AudioSessionPolicy.onInterruptionEnded(shouldResume: false, wasPlaying: true) == .none)
        #expect(AudioSessionPolicy.onInterruptionEnded(shouldResume: true, wasPlaying: false) == .none)
    }

    @Test func unpluggingPauses() {
        #expect(AudioSessionPolicy.onRouteChange(reason: .oldDeviceUnavailable) == .pause)
        #expect(AudioSessionPolicy.onRouteChange(reason: .newDeviceAvailable) == .none)
    }
}