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
    private let token: @Sendable () -> String?
    private let localURL: @Sendable (String) -> URL?

    /// `token` is the current access token (no network: AVPlayer items are
    /// built synchronously). A stale one gets a 401, the player's failure
    /// check renews the sign-in, and the retry plays.
    init(token: @escaping @Sendable () -> String?,
         localURL: @escaping @Sendable (String) -> URL?) {
        self.token = token
        self.localURL = localURL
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
        PlaybackSource(url: DriveURLs.media(fileID: track.id),
                       headers: DriveURLs.headers(token: token()))
    }

    func makeAsset(for track: Track) -> AVURLAsset {
        let source = source(for: track)
        let options: [String: Any] = source.headers.isEmpty
            ? [:]
            : ["AVURLAssetHTTPHeaderFieldsKey": source.headers]
        return AVURLAsset(url: source.url, options: options)
    }
}