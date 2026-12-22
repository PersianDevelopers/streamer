import Foundation

/// What was playing, so the next launch can pick up where the user left off.
struct PlaybackSnapshot: Codable, Equatable {
    var playlistID: String
    var trackID: String
    var position: TimeInterval
    var shuffle: Bool
    var repeatMode: RepeatMode
}

struct PlaybackStateStore {
    private let defaults: UserDefaults
    private let key = "playbackSnapshot"

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    func save(_ snapshot: PlaybackSnapshot) {
        if let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: key)
        }
    }

    func load() -> PlaybackSnapshot? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(PlaybackSnapshot.self, from: data)
    }

    func clear() {
        defaults.removeObject(forKey: key)
    }

    /// The queue to restore, or nil when the saved track is no longer in the playlist.
    static func queue(for snapshot: PlaybackSnapshot, in playlist: Playlist) -> PlaybackQueue? {
        guard let index = playlist.tracks.firstIndex(where: { $0.id == snapshot.trackID }) else { return nil }
        return PlaybackQueue(tracks: playlist.tracks, startAt: index,
                             shuffle: snapshot.shuffle, repeatMode: snapshot.repeatMode)
    }
}
