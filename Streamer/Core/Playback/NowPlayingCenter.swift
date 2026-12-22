import UIKit
import MediaPlayer

/// Lock-screen / Control-Center metadata and remote commands.
@MainActor
final class NowPlayingCenter {
    struct Handlers {
        var play: () -> Void
        var pause: () -> Void
        var toggle: () -> Void
        var next: () -> Void
        var previous: () -> Void
        var seek: (TimeInterval) -> Void
    }

    /// Replaceable so the owner can wire itself in after its own init.
    var handlers: Handlers
    private let center = MPNowPlayingInfoCenter.default()
    private let commands = MPRemoteCommandCenter.shared()

    init(handlers: Handlers) {
        self.handlers = handlers

        commands.playCommand.addTarget { [weak self] _ in self?.handlers.play(); return .success }
        commands.pauseCommand.addTarget { [weak self] _ in self?.handlers.pause(); return .success }
        commands.togglePlayPauseCommand.addTarget { [weak self] _ in self?.handlers.toggle(); return .success }
        commands.nextTrackCommand.addTarget { [weak self] _ in self?.handlers.next(); return .success }
        commands.previousTrackCommand.addTarget { [weak self] _ in self?.handlers.previous(); return .success }
        commands.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            self?.handlers.seek(event.positionTime)
            return .success
        }
    }

    func update(track: Track?, playlistName: String?, elapsed: TimeInterval,
                duration: TimeInterval?, isPlaying: Bool, artwork: UIImage?) {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track?.title ?? track?.fileName ?? "Streamer",
            MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsed,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1 : 0,
        ]
        if let artist = track?.artist { info[MPMediaItemPropertyArtist] = artist }
        if let playlistName { info[MPMediaItemPropertyAlbumTitle] = playlistName }
        if let duration, duration.isFinite, duration > 0 {
            info[MPMediaItemPropertyPlaybackDuration] = duration
        }
        if let artwork {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: artwork.size) { _ in artwork }
        }
        center.nowPlayingInfo = info
    }
}