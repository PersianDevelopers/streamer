import Foundation
import Testing

@testable import Streamer

struct LibraryScannerTests {
    private func file(_ id: String, _ name: String, audio: Bool = true) -> DriveFile {
        DriveFile(id: id, name: name,
                  mimeType: audio ? "audio/mpeg" : "image/jpeg",
                  size: "100", modifiedTime: nil)
    }

    private func folder(_ id: String, _ name: String) -> DriveFile {
        DriveFile(id: id, name: name, mimeType: "application/vnd.google-apps.folder",
                  size: nil, modifiedTime: nil)
    }

    private func makeFetcher(folders: [String: DriveFile], children: [String: [DriveFile]]) -> FakeDriveFetcher {
        FakeDriveFetcher(folders: folders, children: children)
    }

    @Test func rootFilesBecomeFirstPlaylist() async throws {
        let fetcher = makeFetcher(
            folders: ["root": folder("root", "Music")],
            children: [
                "root": [
                    file("b", "b.mp3"),
                    file("a", "a.mp3"),
                    folder("rock", "Rock"),
                ],
                "rock": [file("x", "x.mp3")],
            ])
        let library = try await LibraryScanner(drive: fetcher).scan(DriveLink(folderID: "root", resourceKey: nil))
        #expect(library.playlists.map(\.name) == ["Music", "Rock"])
        #expect(library.playlists.first?.isRoot == true)
        #expect(library.playlists.first?.tracks.map(\.fileName) == ["a.mp3", "b.mp3"])
    }

    @Test func nestedFoldersUsePathNames() async throws {
        let fetcher = makeFetcher(
            folders: ["root": folder("root", "Music"), "80s": folder("80s", "80s")],
            children: [
                "root": [folder("80s", "80s")],
                "80s": [folder("italo", "Italo")],
                "italo": [file("y", "y.mp3")],
            ])
        let library = try await LibraryScanner(drive: fetcher).scan(DriveLink(folderID: "root", resourceKey: nil))
        #expect(library.playlists.map(\.name) == ["Music", "80s / Italo"])
    }

    @Test func ignoresNonAudioFiles() async throws {
        let fetcher = makeFetcher(
            folders: ["root": folder("root", "Music"), "rock": folder("rock", "Rock"),
                      "empty": folder("empty", "Empty")],
            children: [
                "root": [folder("rock", "Rock"), folder("empty", "Empty")],
                "rock": [
                    file("cover", "cover.jpg", audio: false),
                    DriveFile(id: "notes", name: "notes", mimeType: "application/vnd.google-apps.document", size: nil, modifiedTime: nil),
                    DriveFile(id: "shortcut", name: "link", mimeType: "application/vnd.google-apps.shortcut", size: nil, modifiedTime: nil),
                    file("x", "x.mp3"),
                ],
                "empty": [file("cover", "cover.jpg", audio: false)],
            ])
        let library = try await LibraryScanner(drive: fetcher).scan(DriveLink(folderID: "root", resourceKey: nil))
        #expect(library.playlists.map(\.name) == ["Music", "Rock"])
        #expect(library.playlist(id: "rock")?.tracks.map(\.fileName) == ["x.mp3"])
    }

    @Test func naturalTrackOrdering() async throws {
        let fetcher = makeFetcher(
            folders: ["root": folder("root", "Music")],
            children: [
                "root": [
                    file("10", "10 b.mp3"),
                    file("2", "2 a.mp3"),
                    file("x", "x.mp3"),
                ],
            ])
        let library = try await LibraryScanner(drive: fetcher).scan(DriveLink(folderID: "root", resourceKey: nil))
        #expect(library.playlists.first?.tracks.map(\.fileName) == ["2 a.mp3", "10 b.mp3", "x.mp3"])
    }

    @Test func respectsMaxDepth() async throws {
        let fetcher = makeFetcher(
            folders: ["root": folder("root", "Music")],
            children: [
                "root": [folder("d1", "D1")],
                "d1": [folder("d2", "D2")],
                "d2": [folder("d3", "D3")],
                "d3": [folder("d4", "D4")],
                "d4": [file("deep", "deep.mp3")],
            ])
        let library = try await LibraryScanner(drive: fetcher, maxDepth: 3)
            .scan(DriveLink(folderID: "root", resourceKey: nil))
        #expect(library.playlists.map(\.name) == ["Music"])
    }
}