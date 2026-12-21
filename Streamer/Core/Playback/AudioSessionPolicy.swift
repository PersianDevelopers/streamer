import AVFoundation

/// Pure decision logic for audio-session events; `AudioSessionManager` applies it.
enum AudioSessionPolicy {
    enum Action: Equatable { case pause, resume, none }

    static func onInterruptionBegan() -> Action { .pause }

    /// Resumes only when the system says it should AND we were playing before.
    static func onInterruptionEnded(shouldResume: Bool, wasPlaying: Bool) -> Action {
        shouldResume && wasPlaying ? .resume : .none
    }

    /// Unplugging headphones pauses; a new route alone doesn't.
    static func onRouteChange(reason: AVAudioSession.RouteChangeReason) -> Action {
        reason == .oldDeviceUnavailable ? .pause : .none
    }
}