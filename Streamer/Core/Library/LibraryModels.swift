import Foundation

struct Track: Codable, Hashable, Identifiable {
    let id: String            // Drive file id
    let fileName: String
    let mimeType: String
    let size: Int64?
    var title: String
    var artist: String?
    var trackNumber: Int?
    var duration: TimeInterval?
    var hasArtwork: Bool
    var metadataLoaded: Bool
}

struct Playlist: Codable, Hashable, Identifiable {
    let id: String            // folder id
    var name: String
    var tracks: [Track]
    var isRoot: Bool
}

struct Library: Codable, Equatable {
    var rootFolderID: String
    var rootName: String
    var playlists: [Playlist]
    var scannedAt: Date

    var allTracks: [Track] {
        playlists.flatMap(\.tracks)
    }

    func playlist(id: String) -> Playlist? {
        playlists.first { $0.id == id }
    }
}