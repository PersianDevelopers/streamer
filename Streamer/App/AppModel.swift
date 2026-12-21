import Foundation
import Observation
import UIKit

/// The composition root: one instance for the phone UI and CarPlay, holding
/// every store the app is built from.
@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    let apiKey: APIKeyStore
    let library: LibraryStore
    let player: PlayerController
    let artwork: ArtworkCache
    let downloads: DownloadManager

    var appearance: Appearance {
        didSet { UserDefaults.standard.set(appearance.rawValue, forKey: "appearance") }
    }
    var isNowPlayingPresented = false

    var needsOnboarding: Bool { !apiKey.hasKey || library.link == nil }

    private let resolver: TrackURLResolver
    private let metadataLoader = MetadataLoader()
    private var metadataLoading = Set<String>()

    private init() {
        let keychain = KeychainStore()
        let apiKey = APIKeyStore(store: keychain)

        let downloads = DownloadManager()
        let artwork = ArtworkCache(directory: Self.artworkDirectory)

        let resolver = TrackURLResolver(apiKey: { apiKey.current() }, bundleID: appBundleID,
                                        localURL: { downloads.localURL(for: $0) })
        let drive = DriveClient(apiKey: { apiKey.current() }, bundleID: appBundleID,
                                http: URLSessionHTTPClient())
        let library = LibraryStore(scan: LibraryScanner(drive: drive).scan,
                                   fileURL: Self.libraryFileURL,
                                   defaults: .standard)

        let player = PlayerController(resolver: resolver)

        self.apiKey = apiKey
        self.library = library
        self.player = player
        self.artwork = artwork
        self.downloads = downloads
        self.resolver = resolver
        self.appearance = Appearance(rawValue: UserDefaults.standard.string(forKey: "appearance") ?? "") ?? .system

        // Wired last so the closure can reference the (now initialized) self.
        player.onTrackChange = { [weak self] track in
            guard let self else { return }
            // Current + preloaded next, loaded only when not yet read.
            for target in [track, self.player.queue?.peekNext()].compactMap(\.self)
            where !target.metadataLoaded {
                Task { await self.loadMetadata(for: target) }
            }
        }

        library.loadCached()
        Task { await library.refresh() }
    }

    /// Reads a track's ID3 metadata (cache first) and merges it into the library.
    private func loadMetadata(for track: Track) async {
        guard !metadataLoading.contains(track.id) else { return }
        metadataLoading.insert(track.id)
        defer { metadataLoading.remove(track.id) }

        var track = track
        var image: UIImage?
        if let cached = artwork.image(for: track.id) {
            image = cached
        } else if let metadata = await metadataLoader.load(asset: resolver.makeAsset(for: track)) {
            if let title = metadata.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
                track.title = title
            }
            if let artist = metadata.artist?.trimmingCharacters(in: .whitespacesAndNewlines), !artist.isEmpty {
                track.artist = artist
            }
            track.duration = metadata.duration
            if let data = metadata.artworkData, artwork.store(data, for: track.id) {
                track.hasArtwork = true
                image = artwork.image(for: track.id)
            }
        }
        track.metadataLoaded = true
        library.updateTrack(track)
        if let image { player.setArtwork(image) }
    }

    private static var artworkDirectory: URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return caches.appendingPathComponent("Artwork", isDirectory: true)
    }

    private static var libraryFileURL: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("library.json")
    }
}

enum Appearance: String, CaseIterable {
    case system, light, dark
}

/// Temporary until Task 14: nothing is downloaded yet.
final class DownloadManager {
    func localURL(for trackID: String) -> URL? { nil }
}