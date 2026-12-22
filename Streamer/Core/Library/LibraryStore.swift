import Foundation
import Observation

@MainActor
@Observable
final class LibraryStore {
    private(set) var library: Library?
    private(set) var link: DriveLink?
    private(set) var isRefreshing: Bool = false
    private(set) var lastDriveError: DriveError?
    var errorMessage: String?
    /// DEBUG `-demoLibrary`: fixture data, never refreshed or saved.
    private(set) var isDemo = false

    private let scan: (DriveLink) async throws -> Library
    private let fileURL: URL
    private let defaults: UserDefaults

    init(scan: @escaping (DriveLink) async throws -> Library, fileURL: URL, defaults: UserDefaults) {
        self.scan = scan
        self.fileURL = fileURL
        self.defaults = defaults
    }

    /// Reads the cached link and library so the app opens instantly.
    func loadCached() {
        if let data = defaults.data(forKey: "rootLink"),
           let decoded = try? JSONDecoder().decode(DriveLink.self, from: data) {
            link = decoded
        }
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode(Library.self, from: data) {
            library = decoded
        }
    }

    func connect(_ link: DriveLink) async throws {
        let scanned = try await scan(link)
        self.link = link
        library = scanned
        lastDriveError = nil
        errorMessage = nil
        persist()
    }

    func refresh() async {
        guard let link, !isDemo else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            let scanned = try await scan(link)
            library = LibraryStore.merge(old: library, new: scanned)
            lastDriveError = nil
            errorMessage = nil
            persist()
        } catch let error as DriveError {
            lastDriveError = error
            errorMessage = error.userMessage
        } catch {
            lastDriveError = .network
            errorMessage = DriveError.network.userMessage
        }
    }

    func updateTrack(_ track: Track) {
        guard var library else { return }
        for index in library.playlists.indices {
            if let trackIndex = library.playlists[index].tracks.firstIndex(where: { $0.id == track.id }) {
                library.playlists[index].tracks[trackIndex] = track
            }
        }
        self.library = library
        persist()
    }

    func disconnect() {
        link = nil
        library = nil
        lastDriveError = nil
        errorMessage = nil
        defaults.removeObject(forKey: "rootLink")
        try? FileManager.default.removeItem(at: fileURL)
    }

    /// Keeps loaded ID3 metadata from `old` for tracks that still exist in `new`.
    static func merge(old: Library?, new: Library) -> Library {
        guard let old else { return new }
        let oldTracks = Dictionary(old.allTracks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var merged = new
        for playlistIndex in merged.playlists.indices {
            for trackIndex in merged.playlists[playlistIndex].tracks.indices {
                var track = merged.playlists[playlistIndex].tracks[trackIndex]
                if let previous = oldTracks[track.id], previous.metadataLoaded {
                    track.title = previous.title
                    track.artist = previous.artist
                    track.duration = previous.duration
                    track.hasArtwork = previous.hasArtwork
                    track.metadataLoaded = true
                    merged.playlists[playlistIndex].tracks[trackIndex] = track
                }
            }
        }
        return merged
    }

    func useDemo(_ library: Library) {
        isDemo = true
        self.library = library
        link = DriveLink(folderID: library.rootFolderID, resourceKey: nil)
    }

    private func persist() {
        guard let library, !isDemo else { return }
        if let link {
            defaults.set(try? JSONEncoder().encode(link), forKey: "rootLink")
        }
        try? FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(library).write(to: fileURL)
    }
}