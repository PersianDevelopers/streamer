import Foundation
import Testing

@testable import Streamer

@MainActor
struct LibraryStoreTests {
    private func makeTrack(id: String, title: String, artist: String? = nil,
                           duration: TimeInterval? = nil, metadataLoaded: Bool = false) -> Track {
        Track(id: id, fileName: "\(id).mp3", mimeType: "audio/mpeg", size: 100,
              title: title, artist: artist, trackNumber: nil, duration: duration,
              hasArtwork: metadataLoaded, metadataLoaded: metadataLoaded)
    }

    private func makeLibrary(playlists: [Playlist], rootName: String = "Music") -> Library {
        Library(rootFolderID: "root", rootName: rootName, playlists: playlists, scannedAt: Date())
    }

    private func tempFileURL() -> URL {
        FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    }

    @Test func connectSavesAndReloads() async throws {
        let fileURL = tempFileURL()
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let playlist = Playlist(id: "root", name: "Music", tracks: [makeTrack(id: "a", title: "A")], isRoot: true)
        let first = makeLibrary(playlists: [playlist])

        let store = LibraryStore(scan: { _ in first }, fileURL: fileURL, defaults: defaults)
        try await store.connect(DriveLink(folderID: "root", resourceKey: nil))

        let reloaded = LibraryStore(scan: { _ in first }, fileURL: fileURL, defaults: defaults)
        reloaded.loadCached()
        #expect(reloaded.library == first)
        #expect(reloaded.link == DriveLink(folderID: "root", resourceKey: nil))
    }

    @Test func failedRefreshKeepsOldLibrary() async throws {
        let fileURL = tempFileURL()
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let playlist = Playlist(id: "root", name: "Music", tracks: [makeTrack(id: "a", title: "A")], isRoot: true)
        let first = makeLibrary(playlists: [playlist])

        var shouldFail = false
        let store = LibraryStore(
            scan: { _ in
                if shouldFail { throw DriveError.network }
                return first
            },
            fileURL: fileURL, defaults: defaults)
        try await store.connect(DriveLink(folderID: "root", resourceKey: nil))

        shouldFail = true
        await store.refresh()
        #expect(store.library == first)
        #expect(store.errorMessage == DriveError.network.userMessage)
    }

    @Test func mergeKeepsLoadedMetadata() {
        let old = makeLibrary(playlists: [Playlist(
            id: "root", name: "Music",
            tracks: [
                makeTrack(id: "a", title: "Parsed A", artist: "Parsed", duration: 200, metadataLoaded: true),
                makeTrack(id: "b", title: "Loaded B", metadataLoaded: true),
            ], isRoot: true)])
        let fresh = makeLibrary(playlists: [Playlist(
            id: "root", name: "Music",
            tracks: [
                makeTrack(id: "a", title: "Parsed A"),          // old has metadata → kept
                makeTrack(id: "b", title: "Loaded B"),          // old has metadata → kept
                makeTrack(id: "c", title: "New C"),             // new track → parsed values
            ], isRoot: true)])
        let merged = LibraryStore.merge(old: old, new: fresh)
        let tracks = merged.playlists[0].tracks
        #expect(tracks[0].metadataLoaded == true)
        #expect(tracks[0].duration == 200)
        #expect(tracks[1].title == "Loaded B")
        #expect(tracks[2].title == "New C")
        #expect(tracks[2].metadataLoaded == false)
    }

    @Test func updateTrackReplacesEverywhere() async throws {
        let fileURL = tempFileURL()
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let track = makeTrack(id: "a", title: "Parsed")
        let store = LibraryStore(
            scan: { _ in makeLibrary(playlists: [Playlist(id: "root", name: "Music", tracks: [track], isRoot: true)]) },
            fileURL: fileURL, defaults: defaults)
        try await store.connect(DriveLink(folderID: "root", resourceKey: nil))

        store.updateTrack(makeTrack(id: "a", title: "ID3 Title", artist: "ID3 Artist",
                                    duration: 123, metadataLoaded: true))
        #expect(store.library?.playlists[0].tracks[0].title == "ID3 Title")
        #expect(store.library?.playlists[0].tracks[0].artist == "ID3 Artist")
    }
}