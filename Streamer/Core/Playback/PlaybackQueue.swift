import Foundation

enum RepeatMode: String, Codable, CaseIterable {
    case off, all, one

    /// off → all → one → off
    func next() -> RepeatMode {
        switch self {
        case .off: return .all
        case .all: return .one
        case .one: return .off
        }
    }
}

struct PlaybackQueue: Codable, Equatable {
    private(set) var tracks: [Track]
    private(set) var order: [Int]        // indices into tracks, play order
    private(set) var position: Int       // index into order
    private(set) var isShuffled: Bool
    var repeatMode: RepeatMode

    init<G: RandomNumberGenerator>(tracks: [Track], startAt: Int, shuffle: Bool,
                                   repeatMode: RepeatMode, using rng: inout G) {
        self.tracks = tracks
        self.repeatMode = repeatMode
        self.isShuffled = shuffle

        var indices = Array(tracks.indices)
        if shuffle, !indices.isEmpty {
            indices.shuffle(using: &rng)
            if let start = indices.firstIndex(of: startAt) {
                indices.swapAt(start, 0)
            }
            self.order = indices
            self.position = 0
        } else {
            self.order = indices
            self.position = min(max(startAt, 0), max(indices.count - 1, 0))
        }
    }

    init(tracks: [Track], startAt: Int, shuffle: Bool, repeatMode: RepeatMode) {
        var rng = SystemRandomNumberGenerator()
        self.init(tracks: tracks, startAt: startAt, shuffle: shuffle,
                  repeatMode: repeatMode, using: &rng)
    }

    var current: Track? {
        guard order.indices.contains(position) else { return nil }
        return tracks[order[position]]
    }

    /// Remaining tracks after `position` in play order, without wrap.
    var upNext: [Track] {
        guard order.indices.contains(position) else { return [] }
        return order.suffix(from: position + 1).compactMap { tracks[$0] }
    }

    /// What auto-advance would play next.
    func peekNext() -> Track? {
        if repeatMode == .one { return current }
        guard order.indices.contains(position) else { return nil }
        guard position + 1 < order.count else {
            guard repeatMode == .all else { return nil }
            return tracks[order[0]]
        }
        return tracks[order[position + 1]]
    }

    /// Moves to the next track. `auto` respects repeat-one; manual next ignores it.
    /// At the end: `.all` wraps, `.off` returns nil and keeps position.
    /// Replaces a track's details (title, artist, artwork flag) without moving it.
    mutating func update(_ track: Track) {
        guard let index = tracks.firstIndex(where: { $0.id == track.id }) else { return }
        tracks[index] = track
    }

    mutating func advance(auto: Bool) -> Track? {
        if auto && repeatMode == .one { return current }
        guard order.indices.contains(position) else { return nil }
        guard position + 1 < order.count else {
            guard repeatMode == .all else { return nil }
            position = 0
            return current
        }
        position += 1
        return current
    }

    /// Position − 1; at 0 with `.all` wraps to the last track, otherwise stays.
    mutating func goBack() -> Track? {
        guard order.indices.contains(position) else { return nil }
        if position == 0 {
            guard repeatMode == .all, !order.isEmpty else { return current }
            position = order.count - 1
            return current
        }
        position -= 1
        return current
    }

    mutating func jump(toTrackID trackID: String) -> Track? {
        guard let trackIndex = tracks.firstIndex(where: { $0.id == trackID }),
              let orderIndex = order.firstIndex(of: trackIndex) else { return nil }
        position = orderIndex
        return current
    }

    /// Current track stays current. On → current first, rest shuffled.
    /// Off → original order restored, position = current's index.
    mutating func setShuffle<G: RandomNumberGenerator>(_ on: Bool, using rng: inout G) {
        guard let currentTrack = current,
              let currentIndex = currentTrackIndex(tracks, currentTrack) else { return }
        isShuffled = on
        if on {
            var shuffled = Array(tracks.indices)
            shuffled.shuffle(using: &rng)
            order = [currentIndex] + shuffled.filter { $0 != currentIndex }
            position = 0
        } else {
            order = Array(tracks.indices)
            position = currentIndex
        }
    }

    /// Inserts right after current; appends to `tracks` if absent, or moves if present.
    mutating func playNext(_ track: Track) {
        let index: Int
        if let existing = tracks.firstIndex(where: { $0.id == track.id }) {
            tracks[existing] = track
            index = existing
            if let orderIndex = order.firstIndex(of: existing) {
                order.remove(at: orderIndex)
            }
        } else {
            tracks.append(track)
            index = tracks.count - 1
        }
        // Current sits at order[position]; place the new track right after it.
        let insertAt = order.firstIndex(of: position).map { $0 + 1 } ?? order.count
        order.insert(index, at: insertAt)
    }

    private func currentTrackIndex(_ tracks: [Track], _ track: Track) -> Int? {
        tracks.firstIndex { $0.id == track.id }
    }
}