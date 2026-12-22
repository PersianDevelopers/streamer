import Foundation
import Testing

@testable import Streamer

struct DriveClientTests {
    @Test func childrenSendsExpectedRequest() async throws {
        let http = FakeHTTPClient([(200, #"{"files":[]}"#)])
        _ = try await DriveClient(apiKey: "K", bundleID: "com.x", http: http, sleep: { _ in })
            .children(of: "F1", resourceKey: "RK")
        let request = http.requests[0]
        let query = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!.queryItems!
        #expect(query.first { $0.name == "q" }?.value == "'F1' in parents and trashed=false")
        #expect(query.first { $0.name == "key" }?.value == "K")
        #expect(request.value(forHTTPHeaderField: "X-Ios-Bundle-Identifier") == "com.x")
        #expect(request.value(forHTTPHeaderField: "X-Goog-Drive-Resource-Keys") == "F1/RK")
    }

    @Test func childrenFollowsPagination() async throws {
        let http = FakeHTTPClient([
            (200, #"{"files":[{"id":"a","name":"1.mp3","mimeType":"audio/mpeg"}],"nextPageToken":"P2"}"#),
            (200, #"{"files":[{"id":"b","name":"2.mp3","mimeType":"audio/mpeg"}]}"#),
        ])
        let files = try await DriveClient(apiKey: "K", bundleID: "b", http: http, sleep: { _ in })
            .children(of: "F", resourceKey: nil)
        #expect(files.map(\.id) == ["a", "b"])
        #expect(http.requests[1].url!.query!.contains("pageToken=P2"))
    }

    @Test func notFoundMapsToFolderNotAccessible() async {
        let client = DriveClient(apiKey: "K", bundleID: "b", http: FakeHTTPClient([(404, "{}")]), sleep: { _ in })
        await #expect(throws: DriveError.folderNotAccessible) {
            try await client.folder(id: "F", resourceKey: nil)
        }
    }

    @Test func invalidKeyMapsToInvalidAPIKey() async {
        let body = #"{"error":{"code":400,"message":"API key not valid. Please pass a valid API key."}}"#
        let client = DriveClient(apiKey: "K", bundleID: "b", http: FakeHTTPClient([(400, body)]), sleep: { _ in })
        await #expect(throws: DriveError.invalidAPIKey) {
            try await client.folder(id: "F", resourceKey: nil)
        }
    }

    @Test func emptyKeyThrowsBeforeNetwork() async {
        let http = FakeHTTPClient([])
        await #expect(throws: DriveError.invalidAPIKey) {
            try await DriveClient(apiKey: "", bundleID: "b", http: http, sleep: { _ in })
                .children(of: "F", resourceKey: nil)
        }
        #expect(http.requests.isEmpty)
    }

    @Test func rateLimitRetriesThreeTimesThenFails() async {
        let http = FakeHTTPClient(Array(repeating: (429, "{}"), count: 4))
        await #expect(throws: DriveError.rateLimited) {
            try await DriveClient(apiKey: "K", bundleID: "b", http: http, sleep: { _ in })
                .children(of: "F", resourceKey: nil)
        }
        #expect(http.requests.count == 4)
    }

    @Test func keyChangeIsPickedUpImmediately() async throws {
        let box = KeyBox("K1")
        let http = FakeHTTPClient([(200, #"{"files":[]}"#), (200, #"{"files":[]}"#)])
        let client = DriveClient(apiKey: { box.value }, bundleID: "b", http: http, sleep: { _ in })
        _ = try await client.children(of: "F", resourceKey: nil)
        box.value = "K2"
        _ = try await client.children(of: "F", resourceKey: nil)
        #expect(http.requests[1].url!.query!.contains("key=K2"))
    }

    @Test func mediaURLUsesAPIOnly() {
        #expect(DriveURLs.media(fileID: "F1", apiKey: "K").absoluteString
            == "https://www.googleapis.com/drive/v3/files/F1?alt=media&supportsAllDrives=true&key=K")
    }

    @Test func audioDetection() {
        #expect(DriveFile(id: "1", name: "a.MP3", mimeType: "application/octet-stream", size: nil, modifiedTime: nil).isAudio)
        #expect(!DriveFile(id: "2", name: "cover.jpg", mimeType: "image/jpeg", size: nil, modifiedTime: nil).isAudio)
    }
}
struct DriveMediaProbeTests {
    private func probe(_ status: Int, _ body: String) async -> DriveError? {
        let http = FakeHTTPClient([(status, body)])
        return await DriveClient(apiKey: "K", bundleID: "b", http: http, sleep: { _ in })
            .probeMedia(fileID: "F")
    }

    @Test func playableFileHasNoProblem() async {
        #expect(await probe(206, "ID") == nil)
    }

    @Test func googleSorryPageMeansTemporarilyBlocked() async {
        #expect(await probe(403, "<html><head><title>Sorry...</title></head></html>") == .temporarilyBlocked)
    }

    @Test func downloadQuotaMeansTemporarilyBlocked() async {
        let body = #"{"error":{"errors":[{"reason":"downloadQuotaExceeded"}],"code":403}}"#
        #expect(await probe(403, body) == .temporarilyBlocked)
    }

    @Test func invalidKeyIsReported() async {
        #expect(await probe(400, #"{"error":{"message":"API key not valid."}}"#) == .invalidAPIKey)
    }

    @Test func probeAsksForTwoBytesOnly() async {
        let http = FakeHTTPClient([(206, "ID")])
        _ = await DriveClient(apiKey: "K", bundleID: "b", http: http, sleep: { _ in }).probeMedia(fileID: "F")
        #expect(http.requests[0].value(forHTTPHeaderField: "Range") == "bytes=0-1")
        #expect(http.requests[0].url!.query!.contains("alt=media"))
    }

    @Test func listingBlockedBySorryPageIsReported() async {
        let http = FakeHTTPClient([(403, "<html><title>Sorry...</title></html>")])
        await #expect(throws: DriveError.temporarilyBlocked) {
            _ = try await DriveClient(apiKey: "K", bundleID: "b", http: http, sleep: { _ in })
                .children(of: "F", resourceKey: nil)
        }
    }
}
