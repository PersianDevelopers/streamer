import Foundation

struct DriveFile: Codable, Equatable, Hashable {
    let id: String
    let name: String
    let mimeType: String
    let size: String?
    let modifiedTime: Date?

    var isFolder: Bool { mimeType == "application/vnd.google-apps.folder" }

    var isAudio: Bool {
        if mimeType.hasPrefix("audio/") { return true }
        let extensionSuffix = (name as NSString).pathExtension.lowercased()
        return Self.audioExtensions.contains(extensionSuffix)
    }

    static let audioExtensions: Set<String> = ["mp3", "m4a", "aac", "wav", "aif", "aiff", "flac"]
}

struct DriveFileList: Decodable {
    let files: [DriveFile]
    let nextPageToken: String?
}

enum DriveError: Error, Equatable {
    case invalidAPIKey
    /// The Google sign-in is missing, expired or was revoked.
    case signInExpired
    case folderNotAccessible
    case rateLimited
    /// Google's "Sorry…" anti-automation page, or a file's download quota.
    case temporarilyBlocked
    case network
    case http(Int)
    case decoding

    var userMessage: String {
        switch self {
        case .invalidAPIKey:
            return "The Google Drive API key is missing or invalid."
        case .folderNotAccessible:
            return "Can't open this folder. Make sure it's shared as 'Anyone with the link'."
        case .rateLimited:
            return "Google Drive is busy. Try again in a minute."
        case .signInExpired:
            return "Your Google sign-in has expired. Sign in again in Settings."
        case .temporarilyBlocked:
            return "Google is limiting downloads from your network right now. Try again in a little while."
        case .network:
            return "You're offline. Check your connection and try again."
        case .http, .decoding:
            return "Something went wrong talking to Google Drive."
        }
    }
}

extension JSONDecoder {
    /// Drive's `modifiedTime` looks like `2026-12-21T10:15:30.123456Z`.
    static let driveFile: JSONDecoder = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        let fallback = ISO8601DateFormatter()
        fallback.formatOptions = [.withInternetDateTime]

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            if let date = formatter.date(from: string) { return date }
            if let date = fallback.date(from: string) { return date }
            throw DecodingError.dataCorruptedError(
                in: container, debugDescription: "Invalid ISO 8601 date: \(string)")
        }
        return decoder
    }()
}