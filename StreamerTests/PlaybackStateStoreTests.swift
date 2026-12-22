import Foundation
import Testing
@testable import Streamer

struct PlaybackStateStoreTests {
    private let defaults = UserDefaults(suiteName: UUID().uuidString)!

    @Test func roundTrips() {
        let store = PlaybackStateStore(defaults: defaults)
        let snapshot = PlaybackSnapshot(playlistID: "p", trackID: "t", position: 42.5,
                                        shuffle: true, repeatMode: .all)
        store.save(snapshot)
        #expect(store.load() == snapshot)
    }

    @Test func corruptDataReturnsNil() {
        defaults.set(Data("x".utf8), forKey: "playbackSnapshot")
        #expect(PlaybackStateStore(defaults: defaults).load() == nil)
    }

    @Test func clearRemoves() {
        let store = PlaybackStateStore(defaults: defaults)
        store.save(PlaybackSnapshot(playlistID: "p", trackID: "t", position: 0, shuffle: false, repeatMode: .off))
        store.clear()
        #expect(store.load() == nil)
    }

    @Test func restoredQueueStartsAtSavedTrack() throws {
        let tracks = ["a", "b", "c"].map { Track.fixture(id: $0) }
        let playlist = Playlist(id: "p", name: "P", tracks: tracks, isRoot: false)
        let snapshot = PlaybackSnapshot(playlistID: "p", trackID: "b", position: 10, shuffle: false, repeatMode: .one)
        let queue = try #require(PlaybackStateStore.queue(for: snapshot, in: playlist))
        #expect(queue.current?.id == "b")
        #expect(queue.repeatMode == .one)
    }

    @Test func missingTrackGivesNoQueue() {
        let playlist = Playlist(id: "p", name: "P", tracks: [Track.fixture(id: "a")], isRoot: false)
        let snapshot = PlaybackSnapshot(playlistID: "p", trackID: "gone", position: 0, shuffle: false, repeatMode: .off)
        #expect(PlaybackStateStore.queue(for: snapshot, in: playlist) == nil)
    }
}
