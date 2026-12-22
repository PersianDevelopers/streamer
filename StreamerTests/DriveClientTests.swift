import Foundation
import Testing

@testable import Streamer

struct DriveClientTests {
    @Test func childrenSendsExpectedRequest() async throws {
        let http = FakeHTTPClient([(200, #"{"files":[]}"#)])
        _ = try await DriveClient(token: "T", http: http, sleep: { _ in })
            .children(of: "F1", resourceKey: "RK")
        let request = http.requests[0]
        let query = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!.queryItems!
        #expect(query.first { $0.name == "q" }?.value == "'F1' in parents and trashed=false")
        #expect(query.first { $0.name == "key" } == nil)
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer T")
        #expect(request.value(forHTTPHeaderField: "X-Goog-Drive-Resource-Keys") == "F1/RK")
    }

    @Test func childrenFollowsPagination() async throws {
        let http = FakeHTTPClient([
            (200, #"{"files":[{"id":"a","name":"1.mp3","mimeType":"audio/mpeg"}],"nextPageToken":"P2"}"#),
            (200, #"{"files":[{"id":"b","name":"2.mp3","mimeType":"audio/mpeg"}]}"#),
        ])
        let files = try await DriveClient(token: "T", http: http, sleep: { _ in })
            .children(of: "F", resourceKey: nil)
        #expect(files.map(\.id) == ["a", "b"])
        #expect(http.requests[1].url!.query!.contains("pageToken=P2"))
    }

    @Test func notFoundMapsToFolderNotAccessible() async {
        let client = DriveClient(token: "T", http: FakeHTTPClient([(404, "{}")]), sleep: { _ in })
        await #expect(throws: DriveError.folderNotAccessible) {
            try await client.folder(id: "F", resourceKey: nil)
        }
    }

    @Test func signedOutThrowsBeforeNetwork() async {
        let http = FakeHTTPClient([])
        await #expect(throws: DriveError.signInExpired) {
            try await DriveClient(token: nil, http: http, sleep: { _ in })
                .children(of: "F", resourceKey: nil)
        }
        #expect(http.requests.isEmpty)
    }

    @Test func rejectedTokenMeansSignInAgain() async {
        let client = DriveClient(token: "T", http: FakeHTTPClient([(401, #"{"error":{"code":401}}"#)]), sleep: { _ in })
        await #expect(throws: DriveError.signInExpired) {
            try await client.folder(id: "F", resourceKey: nil)
        }
    }

    @Test func rateLimitRetriesThreeTimesThenFails() async {
        let http = FakeHTTPClient(Array(repeating: (429, "{}"), count: 4))
        await #expect(throws: DriveError.rateLimited) {
            try await DriveClient(token: "T", http: http, sleep: { _ in })
                .children(of: "F", resourceKey: nil)
        }
        #expect(http.requests.count == 4)
    }

    @Test func renewedTokenIsUsedForTheNextRequest() async throws {
        let box = KeyBox("T1")
        let http = FakeHTTPClient([(200, #"{"files":[]}"#), (200, #"{"files":[]}"#)])
        let client = DriveClient(token: { box.value }, http: http, sleep: { _ in })
        _ = try await client.children(of: "F", resourceKey: nil)
        box.value = "T2"
        _ = try await client.children(of: "F", resourceKey: nil)
        #expect(http.requests[1].value(forHTTPHeaderField: "Authorization") == "Bearer T2")
    }

    @Test func mediaURLUsesAPIOnly() {
        #expect(DriveURLs.media(fileID: "F1").absoluteString
            == "https://www.googleapis.com/drive/v3/files/F1?alt=media&supportsAllDrives=true")
    }

    @Test func audioDetection() {
        #expect(DriveFile(id: "1", name: "a.MP3", mimeType: "application/octet-stream", size: nil, modifiedTime: nil).isAudio)
        #expect(!DriveFile(id: "2", name: "cover.jpg", mimeType: "image/jpeg", size: nil, modifiedTime: nil).isAudio)
    }
}
struct DriveMediaProbeTests {
    private func probe(_ status: Int, _ body: String) async -> DriveError? {
        let http = FakeHTTPClient([(status, body)])
        return await DriveClient(token: "T", http: http, sleep: { _ in })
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

    @Test func rejectedTokenIsReported() async {
        #expect(await probe(401, #"{"error":{"code":401}}"#) == .signInExpired)
    }

    @Test func probeWhileSignedOutSendsNothing() async {
        let http = FakeHTTPClient([])
        #expect(await DriveClient(token: nil, http: http, sleep: { _ in }).probeMedia(fileID: "F") == .signInExpired)
        #expect(http.requests.isEmpty)
    }

    @Test func probeAsksForTwoBytesOnly() async {
        let http = FakeHTTPClient([(206, "ID")])
        _ = await DriveClient(token: "T", http: http, sleep: { _ in }).probeMedia(fileID: "F")
        #expect(http.requests[0].value(forHTTPHeaderField: "Range") == "bytes=0-1")
        #expect(http.requests[0].url!.query!.contains("alt=media"))
    }

    @Test func listingBlockedBySorryPageIsReported() async {
        let http = FakeHTTPClient([(403, "<html><title>Sorry...</title></html>")])
        await #expect(throws: DriveError.temporarilyBlocked) {
            _ = try await DriveClient(token: "T", http: http, sleep: { _ in })
                .children(of: "F", resourceKey: nil)
        }
    }
}
