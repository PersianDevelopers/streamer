import AVFoundation

/// Configures the shared audio session (.playback) and forwards interruption /
/// route-change decisions from `AudioSessionPolicy` to the controller.
final class AudioSessionManager: NSObject {
    var onAction: (AudioSessionPolicy.Action) -> Void
    private let session: AVAudioSession

    init(session: AVAudioSession = .sharedInstance(),
         onAction: @escaping (AudioSessionPolicy.Action) -> Void = { _ in }) {
        self.session = session
        self.onAction = onAction
        super.init()
        session.beginInterruptionObservation { [weak self] began, shouldResume in
            self?.handleInterruption(began: began, shouldResume: shouldResume)
        }
        session.beginRouteChangeObservation { [weak self] reason in
            self?.onAction(AudioSessionPolicy.onRouteChange(reason: reason))
        }
    }

    func activate() {
        try? session.setCategory(.playback, mode: .default)
        try? session.setActive(true)
    }

    private func handleInterruption(began: Bool, shouldResume: Bool) {
        if began {
            wasPlaying = session.isOtherAudioPlaying ? true : nil
            onAction(AudioSessionPolicy.onInterruptionBegan())
        } else {
            let action = AudioSessionPolicy.onInterruptionEnded(
                shouldResume: shouldResume, wasPlaying: wasPlaying ?? false)
            wasPlaying = nil
            if action != .none { onAction(action) }
        }
    }

    private var wasPlaying: Bool?
}

private extension AVAudioSession {
    /// `AVAudioSession` interruption/route observations are notification-based.
    func beginInterruptionObservation(_ handler: @escaping (Bool, Bool) -> Void) {
        let center = NotificationCenter.default
        center.addObserver(forName: AVAudioSession.interruptionNotification, object: self, queue: .main) { note in
            guard let info = note.userInfo,
                  let type = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let typeValue = AVAudioSession.InterruptionType(rawValue: type) else { return }
            let shouldResume: Bool
            if typeValue == .ended {
                let options = (info[AVAudioSessionInterruptionOptionKey] as? UInt) ?? 0
                shouldResume = AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume)
            } else {
                shouldResume = false
            }
            handler(typeValue == .began, shouldResume)
        }
    }

    func beginRouteChangeObservation(_ handler: @escaping (AVAudioSession.RouteChangeReason) -> Void) {
        let center = NotificationCenter.default
        center.addObserver(forName: AVAudioSession.routeChangeNotification, object: self, queue: .main) { note in
            guard let info = note.userInfo,
                  let reasonValue = info[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: reasonValue) else { return }
            handler(reason)
        }
    }
}