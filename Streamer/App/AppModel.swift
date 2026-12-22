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
    let account: GoogleAccount
    let library: LibraryStore
    let player: PlayerController
    let artwork: ArtworkCache
    let downloads: DownloadManager

    var appearance: Appearance {
        didSet { UserDefaults.standard.set(appearance.rawValue, forKey: "appearance") }
    }
    var isNowPlayingPresented = false
    var isUpNextShown = false
    var selectedTab: AppTab = .library
    /// Playlist ids pushed on the Library tab ("Go to Playlist" appends here).
    var libraryPath: [String] = []

    var needsOnboarding: Bool {
        if library.isDemo { return false }
        return !(apiKey.hasKey || account.isSignedIn) || library.link == nil
    }

    /// Dismisses Now Playing and shows a playlist on the Library tab.
    func showPlaylist(id: String) {
        isNowPlayingPresented = false
        selectedTab = .library
        libraryPath = [id]
    }

    private let resolver: TrackURLResolver
    private let playbackState = PlaybackStateStore(defaults: .standard)
    private let metadataLoader = MetadataLoader()
    /// Bumped when new artwork is cached, so cover views redraw.
    private(set) var artworkRevision = 0
    private var metadataLoading = Set<String>()

    private init() {
        let keychain = KeychainStore()
        #if DEBUG
        let debug = DebugLaunchOptions.current
        if debug.resetState { DebugLaunchOptions.wipeState(keys: keychain) }
        if let key = debug.apiKey, keychain.string(for: "driveAPIKey") == nil {
            try? keychain.set(key, for: "driveAPIKey")
        }
        #endif
        let apiKey = APIKeyStore(store: keychain)
        let account = GoogleAccount(store: keychain, oauth: GoogleOAuth(http: URLSessionHTTPClient()))
        // Signed in: requests carry the account's token. Otherwise the API key.
        let auth: @Sendable () -> DriveAuth = {
            if let token = account.accessToken() { return .bearer(token) }
            return .apiKey(apiKey.current())
        }

        let downloads = DownloadManager(
            directory: Self.downloadsDirectory,
            request: { track in
                let credentials = auth()
                var request = URLRequest(url: DriveURLs.media(fileID: track.id, auth: credentials))
                credentials.headers(bundleID: appBundleID).forEach { request.setValue($1, forHTTPHeaderField: $0) }
                return request
            },
            fetch: Self.downloadToTemporaryFile)
        let artwork = ArtworkCache(directory: Self.artworkDirectory)

        let resolver = TrackURLResolver(auth: auth, bundleID: appBundleID,
                                        localURL: { Self.localURL(for: $0, downloads: downloads) })
        let drive = DriveClient(auth: auth, bundleID: appBundleID,
                                http: URLSessionHTTPClient())
        let library = LibraryStore(scan: LibraryScanner(drive: drive).scan,
                                   fileURL: Self.libraryFileURL,
                                   defaults: .standard)

        let player = PlayerController(resolver: resolver)

        self.apiKey = apiKey
        self.account = account
        self.library = library
        self.player = player
        self.artwork = artwork
        self.downloads = downloads
        self.resolver = resolver
        self.appearance = Appearance(rawValue: UserDefaults.standard.string(forKey: "appearance") ?? "") ?? .system

        player.diagnoseFailure = { track in
            guard !track.id.hasPrefix("demo-") else { return nil }
            let cause = await drive.probeMedia(fileID: track.id)
            // An expired token is fixed by refreshing; then the retry plays.
            if cause == .signInExpired, await account.refreshIfNeeded(force: true) { return nil }
            return cause
        }

        // Wired last so the closure can reference the (now initialized) self.
        player.onTrackChange = { [weak self] track in
            guard let self else { return }
            self.savePlaybackState()
            // Show this song's own art at once (nil until it has loaded).
            self.player.setArtwork(self.artwork.image(for: track.id))
            // Current + preloaded next, loaded only when not yet read.
            for target in [track, self.player.queue?.peekNext()].compactMap(\.self)
            where !target.metadataLoaded {
                Task { await self.loadMetadata(for: target) }
            }
        }

        #if DEBUG
        if debug.demoLibrary {
            library.useDemo(DebugLaunchOptions.demoLibrary())
            applyDebugScreen(debug.openScreen)
            return
        }
        #endif
        library.loadCached()
        restorePlaybackState()
        Task {
            await account.refreshIfNeeded()
            await library.refresh()
        }
        keepSignInFresh()
        #if DEBUG
        applyDebugScreen(debug.openScreen)
        #endif
    }

    /// Refreshes the Google access token a few minutes before it expires.
    private func keepSignInFresh() {
        Task { [account] in
            while !Task.isCancelled {
                if account.isSignedIn { await account.refreshIfNeeded() }
                let wait = account.isSignedIn ? account.secondsUntilRefresh : 60
                try? await Task.sleep(for: .seconds(wait))
            }
        }
    }

    /// Saves what's playing (called on track change and when the app backgrounds).
    func savePlaybackState() {
        guard !library.isDemo, let queue = player.queue, let track = queue.current,
              let playlistID = player.playlistID else { return }
        playbackState.save(PlaybackSnapshot(playlistID: playlistID, trackID: track.id,
                                            position: player.elapsed, shuffle: queue.isShuffled,
                                            repeatMode: queue.repeatMode))
    }

    /// Puts the last session back, paused. Drops it if the song is gone.
    private func restorePlaybackState() {
        guard let snapshot = playbackState.load() else { return }
        guard let playlist = library.library?.playlist(id: snapshot.playlistID),
              let queue = PlaybackStateStore.queue(for: snapshot, in: playlist) else {
            playbackState.clear()
            return
        }
        player.restore(queue: queue, playlistID: playlist.id, playlistName: playlist.name,
                       position: snapshot.position)
    }

    nonisolated private static func localURL(for trackID: String, downloads: DownloadManager) -> URL? {
        #if DEBUG
        if trackID.hasPrefix("demo-") { return DebugLaunchOptions.silentAudioURL }
        #endif
        return downloads.localURL(for: trackID)
    }

    #if DEBUG
    private func applyDebugScreen(_ screen: DebugLaunchOptions.Screen?) {
        guard let screen, let first = library.library?.playlists.first(where: { !$0.isRoot }) else { return }
        switch screen {
        case .onboarding, .library: break
        case .playlist: libraryPath = [first.id]
        case .search: selectedTab = .search
        case .settings: selectedTab = .settings
        case .nowPlaying, .upNext:
            let queue = PlaybackQueue(tracks: first.tracks, startAt: 0, shuffle: false, repeatMode: .off)
            player.restore(queue: queue, playlistID: first.id, playlistName: first.name, position: 0)
            isUpNextShown = screen == .upNext
            // Present after the first frame so the sheet attaches to the window.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(400))
                self.isNowPlayingPresented = true
            }
        }
    }
    #endif

    /// Reads a track's ID3 metadata (cache first) and merges it into the library.
    private func loadMetadata(for track: Track) async {
        guard !metadataLoading.contains(track.id) else { return }
        metadataLoading.insert(track.id)
        defer { metadataLoading.remove(track.id) }

        var track = track
        // A failed read (offline, Drive refused) leaves the track unloaded so
        // the next play tries again.
        // Only read tags from the asset the player is already streaming: no
        // second download, and nothing is fetched while playback is stopped.
        guard let asset = player.asset(for: track.id),
              let metadata = await metadataLoader.load(asset: asset) else { return }
        do {
            if let title = metadata.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
                track.title = title
            }
            if let artist = metadata.artist?.trimmingCharacters(in: .whitespacesAndNewlines), !artist.isEmpty {
                track.artist = artist
            }
            track.duration = metadata.duration
            if let data = metadata.artworkData, artwork.store(data, for: track.id) {
                track.hasArtwork = true
                artworkRevision += 1
            }
        }
        track.metadataLoaded = true
        library.updateTrack(track)
        player.updateTrack(track)
        if player.currentTrack?.id == track.id, let image = artwork.image(for: track.id) {
            player.setArtwork(image)
        }
    }

    /// Downloads one file and moves it out of URLSession's temp location at once.
    nonisolated private static func downloadToTemporaryFile(_ request: URLRequest) async throws -> URL {
        let (url, response) = try await URLSession.shared.download(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            try? FileManager.default.removeItem(at: url)
            throw DriveError.http((response as? HTTPURLResponse)?.statusCode ?? 0)
        }
        let kept = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.moveItem(at: url, to: kept)
        return kept
    }

    private static var downloadsDirectory: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("Downloads", isDirectory: true)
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

enum AppTab: Hashable {
    case library, settings, search
}
