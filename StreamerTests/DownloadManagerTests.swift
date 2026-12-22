import Foundation
import Testing
@testable import Streamer

@MainActor
struct DownloadManagerTests {
    private let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("downloads-\(UUID().uuidString)", isDirectory: true)

    private func playlist(_ ids: [String]) -> Playlist {
        Playlist(id: "p", name: "P",
                 tracks: ids.map { Track.fixture(id: $0) },
                 isRoot: false)
    }

    /// A fetch that writes `body` to a fresh temp file and records requests.
    private final class FakeFetch: @unchecked Sendable {
        var body: Data
        var requests: [URLRequest] = []
        init(_ body: String) { self.body = Data(body.utf8) }
        func fetch(_ request: URLRequest) async throws -> URL {
            requests.append(request)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try body.write(to: url)
            return url
        }
    }

    private func manager(_ fake: FakeFetch) -> DownloadManager {
        DownloadManager(directory: directory,
                        request: { track in
                            var r = URLRequest(url: DriveURLs.media(fileID: track.id, apiKey: "K"))
                            DriveURLs.headers(bundleID: "com.x").forEach { r.setValue($1, forHTTPHeaderField: $0) }
                            return r
                        },
                        fetch: { try await fake.fetch($0) })
    }

    private func waitUntilIdle(_ m: DownloadManager, ids: [String]) async throws {
        for _ in 0..<200 {
            let busy = ids.contains { id in
                switch m.state(for: id) {
                case .queued, .downloading: true
                default: false
                }
            }
            if !busy { return }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    @Test func downloadMovesFileAndReportsLocalURL() async throws {
        let fake = FakeFetch("ID3 fake audio bytes")
        let m = manager(fake)
        m.download(playlist(["a", "b"]))
        try await waitUntilIdle(m, ids: ["a", "b"])
        #expect(m.state(for: "a") == .downloaded)
        #expect(m.localURL(for: "a") != nil)
        #expect(m.isFullyDownloaded(playlist(["a", "b"])))
        #expect(m.totalBytes() > 0)
    }

    @Test func htmlOrJSONErrorBodyIsRejected() async throws {
        for body in ["<!DOCTYPE html><html></html>", #"{"error":{}}"#] {
            let m = manager(FakeFetch(body))
            m.download(playlist(["x"]))
            try await waitUntilIdle(m, ids: ["x"])
            #expect(m.state(for: "x") == .failed)
            #expect(m.localURL(for: "x") == nil)
            m.removeAll()
        }
    }

    @Test func requestCarriesAPIURLAndHeaders() async throws {
        let fake = FakeFetch("ID3")
        let m = manager(fake)
        m.download(playlist(["a"]))
        try await waitUntilIdle(m, ids: ["a"])
        let request = try #require(fake.requests.first)
        #expect(request.url?.host == "www.googleapis.com")
        #expect(request.url?.query?.contains("alt=media") == true)
        #expect(request.value(forHTTPHeaderField: "X-Ios-Bundle-Identifier") == "com.x")
    }

    @Test func removeDeletesFiles() async throws {
        let m = manager(FakeFetch("ID3"))
        let p = playlist(["a"])
        m.download(p)
        try await waitUntilIdle(m, ids: ["a"])
        m.remove(p)
        #expect(m.localURL(for: "a") == nil)
        #expect(m.totalBytes() == 0)
        #expect(m.state(for: "a") == .none)
    }

    @Test func alreadyDownloadedTracksAreNotFetchedAgain() async throws {
        let fake = FakeFetch("ID3")
        let m = manager(fake)
        m.download(playlist(["a"]))
        try await waitUntilIdle(m, ids: ["a"])
        m.download(playlist(["a"]))
        try await waitUntilIdle(m, ids: ["a"])
        #expect(fake.requests.count == 1)
    }
}
