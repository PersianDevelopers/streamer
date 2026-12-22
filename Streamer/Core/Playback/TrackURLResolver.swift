import AVFoundation
import Foundation

/// A playable source: URL plus the headers AVPlayer needs to fetch it.
struct PlaybackSource: Equatable {
    let url: URL
    let headers: [String: String]
    var isLocal: Bool { url.isFileURL }
}

/// Turns a `Track` into a playable `AVURLAsset`, preferring a downloaded file
/// over the Drive API media URL.
struct TrackURLResolver {
    private let auth: @Sendable () -> DriveAuth
    private let bundleID: String
    private let localURL: @Sendable (String) -> URL?

    init(auth: @escaping @Sendable () -> DriveAuth, bundleID: String,
         localURL: @escaping @Sendable (String) -> URL?) {
        self.auth = auth
        self.bundleID = bundleID
        self.localURL = localURL
    }

    init(apiKey: @escaping @Sendable () -> String, bundleID: String,
         localURL: @escaping @Sendable (String) -> URL?) {
        self.init(auth: { .apiKey(apiKey()) }, bundleID: bundleID, localURL: localURL)
    }

    /// Local download when present, otherwise the Drive API media source.
    func source(for track: Track) -> PlaybackSource {
        if let local = localURL(track.id) {
            return PlaybackSource(url: local, headers: [:])
        }
        return remoteSource(for: track)
    }

    /// Always the API media source (used by downloads).
    func remoteSource(for track: Track) -> PlaybackSource {
        let auth = auth()
        return PlaybackSource(url: DriveURLs.media(fileID: track.id, auth: auth),
                              headers: auth.headers(bundleID: bundleID))
    }

    func makeAsset(for track: Track) -> AVURLAsset {
        let source = source(for: track)
        let options: [String: Any] = source.headers.isEmpty
            ? [:]
            : ["AVURLAssetHTTPHeaderFieldsKey": source.headers]
        return AVURLAsset(url: source.url, options: options)
    }
}