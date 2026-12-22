import Foundation
import Testing

@testable import Streamer

struct PlaybackQueueTests {
    private func makeTracks(_ count: Int) -> [Track] {
        (0..<count).map { i in
            Track(id: "t\(i)", fileName: "t\(i).mp3", mimeType: "audio/mpeg", size: 100,
                  title: "Track \(i)", artist: nil, trackNumber: nil, duration: nil,
                  hasArtwork: false, metadataLoaded: false)
        }
    }

    private func queue(_ tracks: [Track]? = nil, startAt: Int = 0, shuffle: Bool = false,
                       repeatMode: RepeatMode = .off, seed: UInt64 = 42) -> PlaybackQueue {
        var rng = SeededGenerator(seed: seed)
        return PlaybackQueue(tracks: tracks ?? makeTracks(5), startAt: startAt, shuffle: shuffle,
                             repeatMode: repeatMode, using: &rng)
    }

    @Test func sequentialAdvance() {
        var q = queue()
        #expect(q.current?.id == "t0")
        #expect(q.upNext.map(\.id) == ["t1", "t2", "t3", "t4"])
        _ = q.advance(auto: false)
        #expect(q.current?.id == "t1")
        _ = q.advance(auto: false)
        _ = q.advance(auto: false)
        _ = q.advance(auto: false)
        #expect(q.current?.id == "t4")
        #expect(q.upNext.isEmpty)
        // End with repeat off: advance returns nil, keeps position.
        #expect(q.advance(auto: false) == nil)
        #expect(q.current?.id == "t4")
    }

    @Test func repeatAllWraps() {
        var q = queue(repeatMode: .all)
        for _ in 0..<4 { _ = q.advance(auto: false) }
        #expect(q.current?.id == "t4")
        #expect(q.peekNext()?.id == "t0")
        _ = q.advance(auto: false)
        #expect(q.current?.id == "t0")
        #expect(q.position == 0)
    }

    @Test func repeatOneAutoStaysManualMoves() {
        var q = queue(repeatMode: .one)
        _ = q.advance(auto: true)
        #expect(q.current?.id == "t0")
        _ = q.advance(auto: false)
        #expect(q.current?.id == "t1")
    }

    @Test func shuffleKeepsCurrentFirstAndIsPermutation() {
        var q = queue(startAt: 2, shuffle: true)
        #expect(q.current?.id == "t2")
        #expect(q.position == 0)
        #expect(q.order.count == 5)
        #expect(Set(q.order) == Set(0..<5))
    }

    @Test func unshuffleRestoresOrderKeepingCurrent() {
        var q = queue(startAt: 2, shuffle: true)
        var rng = SeededGenerator(seed: 7)
        q.setShuffle(false, using: &rng)
        #expect(q.current?.id == "t2")
        #expect(q.position == 2)
        #expect(q.order == [0, 1, 2, 3, 4])
    }

    @Test func goBackAtStartWithRepeatOffStays() {
        var q = queue()
        #expect(q.goBack()?.id == "t0")
        #expect(q.position == 0)
        _ = q.advance(auto: false)
        #expect(q.goBack()?.id == "t0")
        #expect(q.position == 0)
    }

    @Test func playNextInsertsAfterCurrent() {
        var q = queue()
        q.playNext(q.tracks[3])
        #expect(q.upNext.first?.id == "t3")
        #expect(q.tracks.count == 5) // already existed → moved, not appended
    }

    @Test func jumpToTrackMovesPosition() {
        var q = queue()
        _ = q.jump(toTrackID: "t3")
        #expect(q.current?.id == "t3")
        #expect(q.position == 3)
    }
}
struct PlaybackQueueUpdateTests {
    @Test func updateReplacesTrackDetailsAndKeepsPosition() {
        let tracks = ["a", "b", "c"].map { Track.fixture(id: $0) }
        var queue = PlaybackQueue(tracks: tracks, startAt: 1, shuffle: false, repeatMode: .off)
        var renamed = Track.fixture(id: "b", title: "From ID3")
        renamed.artist = "Artist"
        queue.update(renamed)
        #expect(queue.current?.title == "From ID3")
        #expect(queue.current?.artist == "Artist")
        #expect(queue.position == 1)
        #expect(queue.tracks.count == 3)
    }

    @Test func updateIgnoresUnknownTrack() {
        var queue = PlaybackQueue(tracks: [Track.fixture(id: "a")], startAt: 0, shuffle: false, repeatMode: .off)
        let before = queue
        queue.update(Track.fixture(id: "zzz"))
        #expect(queue == before)
    }
}
