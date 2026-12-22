import Foundation
import Observation

/// Offline copies of tracks, stored as `<directory>/<trackID>.<ext>`.
/// Up to two downloads run at once; all requests go through the Drive API.
@MainActor
@Observable
final class DownloadManager {
    enum State: Equatable {
        case none, queued, downloading(Double), downloaded, failed
    }

    private(set) var states: [String: State] = [:]
    /// Bumped whenever files appear or disappear, so views re-read disk state.
    private(set) var revision = 0

    @ObservationIgnored nonisolated let directory: URL
    @ObservationIgnored private let request: (Track) -> URLRequest
    @ObservationIgnored private let fetch: @Sendable (URLRequest) async throws -> URL
    @ObservationIgnored private var pending: [Track] = []
    @ObservationIgnored private var active = 0
    private let maxConcurrent = 2

    nonisolated private static let extensions = ["mp3", "m4a", "aac", "wav", "aif", "aiff", "flac"]

    init(directory: URL,
         request: @escaping (Track) -> URLRequest,
         fetch: @escaping @Sendable (URLRequest) async throws -> URL) {
        self.directory = directory
        self.request = request
        self.fetch = fetch
        var dir = directory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? dir.setResourceValues(values)
    }

    // MARK: - Queries

    /// The downloaded file, if any. Safe from any thread (used by playback).
    nonisolated func localURL(for trackID: String) -> URL? {
        let fm = FileManager.default
        for ext in Self.extensions {
            let url = directory.appendingPathComponent("\(trackID).\(ext)")
            if fm.fileExists(atPath: url.path) { return url }
        }
        return nil
    }

    func state(for trackID: String) -> State {
        _ = revision
        if let state = states[trackID], state != .downloaded { return state }
        return localURL(for: trackID) != nil ? .downloaded : .none
    }

    func isDownloaded(_ trackID: String) -> Bool {
        state(for: trackID) == .downloaded
    }

    func isFullyDownloaded(_ playlist: Playlist) -> Bool {
        !playlist.tracks.isEmpty && playlist.tracks.allSatisfy { isDownloaded($0.id) }
    }

    /// Done / total while any track of the playlist is queued or downloading.
    func progress(for playlist: Playlist) -> (done: Int, total: Int)? {
        let busy = playlist.tracks.contains { track in
            switch state(for: track.id) {
            case .queued, .downloading: true
            default: false
            }
        }
        guard busy else { return nil }
        let done = playlist.tracks.filter { isDownloaded($0.id) }.count
        return (done, playlist.tracks.count)
    }

    func totalBytes() -> Int64 {
        _ = revision
        let urls = (try? FileManager.default.contentsOfDirectory(at: directory,
                                                                 includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return urls.reduce(0) { sum, url in
            sum + Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
    }

    // MARK: - Actions

    func download(_ playlist: Playlist) {
        for track in playlist.tracks {
            switch state(for: track.id) {
            case .none, .failed:
                states[track.id] = .queued
                pending.append(track)
            default:
                continue
            }
        }
        pump()
    }

    func remove(_ playlist: Playlist) {
        let ids = Set(playlist.tracks.map(\.id))
        pending.removeAll { ids.contains($0.id) }
        for id in ids {
            if let url = localURL(for: id) { try? FileManager.default.removeItem(at: url) }
            states[id] = nil
        }
        revision += 1
    }

    func removeAll() {
        pending.removeAll()
        let urls = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        urls.forEach { try? FileManager.default.removeItem(at: $0) }
        states.removeAll()
        revision += 1
    }

    // MARK: - Queue

    private func pump() {
        while active < maxConcurrent, !pending.isEmpty {
            let track = pending.removeFirst()
            active += 1
            states[track.id] = .downloading(0)
            Task { await run(track) }
        }
    }

    private func run(_ track: Track) async {
        defer {
            active -= 1
            pump()
        }
        do {
            let temp = try await fetch(request(track))
            defer { try? FileManager.default.removeItem(at: temp) }
            try Self.validateAudio(at: temp)
            // Stopped (removed) while downloading: drop the file.
            guard states[track.id] != nil else { return }
            let ext = (track.fileName as NSString).pathExtension.lowercased()
            let destination = directory.appendingPathComponent(
                "\(track.id).\(Self.extensions.contains(ext) ? ext : "mp3")")
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.moveItem(at: temp, to: destination)
            states[track.id] = .downloaded
        } catch {
            if states[track.id] != nil { states[track.id] = .failed }
        }
        revision += 1
    }

    /// Drive error pages are HTML or JSON; real audio never starts with `<` or `{`.
    nonisolated private static func validateAudio(at url: URL) throws {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let first = try handle.read(upToCount: 1)?.first
        guard let first, first != UInt8(ascii: "<"), first != UInt8(ascii: "{") else {
            throw DriveError.decoding
        }
    }
}
