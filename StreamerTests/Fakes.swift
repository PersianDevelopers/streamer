import Foundation

@testable import Streamer

final class InMemorySecretStore: SecretStore, @unchecked Sendable {
    private var storage: [String: String] = [:]

    func string(for account: String) -> String? {
        storage[account]
    }

    func set(_ value: String, for account: String) throws {
        storage[account] = value
    }

    func delete(_ account: String) throws {
        storage[account] = nil
    }
}

final class FakeHTTPClient: HTTPClient, @unchecked Sendable {
    private var responses: [(status: Int, body: String)]
    private(set) var requests: [URLRequest] = []

    init(_ responses: [(status: Int, body: String)]) {
        self.responses = responses
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        guard !responses.isEmpty else {
            throw DriveError.network
        }
        let next = responses.removeFirst()
        let url = request.url ?? URL(string: "https://example.com")!
        let response = HTTPURLResponse(url: url, statusCode: next.status, httpVersion: "HTTP/1.1", headerFields: nil)!
        return (Data(next.body.utf8), response)
    }
}

final class KeyBox: @unchecked Sendable {
    var value: String
    init(_ value: String) { self.value = value }
}

final class FakeDriveFetcher: DriveFetching, @unchecked Sendable {
    private let folders: [String: DriveFile]
    private let children: [String: [DriveFile]]

    init(folders: [String: DriveFile], children: [String: [DriveFile]]) {
        self.folders = folders
        self.children = children
    }

    func folder(id: String, resourceKey: String?) async throws -> DriveFile {
        guard let file = folders[id] else { throw DriveError.folderNotAccessible }
        return file
    }

    func children(of folderID: String, resourceKey: String?) async throws -> [DriveFile] {
        children[folderID] ?? []
    }
}

/// Deterministic SplitMix64 for seeded shuffle tests.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64 = 42) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state = state &+ 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

extension Track {
    static func fixture(id: String, title: String = "Fixture") -> Track {
        Track(id: id, fileName: "\(id).mp3", mimeType: "audio/mpeg", size: 100,
              title: title, artist: nil, trackNumber: nil, duration: nil,
              hasArtwork: false, metadataLoaded: false)
    }
}