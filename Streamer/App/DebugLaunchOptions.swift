#if DEBUG
import Foundation

/// DEBUG-only launch switches for simulator checks without taps
/// (see "Simulator Guide 5A" in the plan):
///   -demoLibrary YES   built-in fixture library, no network, no API key
///   -openScreen <s>    onboarding | library | playlist | nowPlaying | upNext | search | settings
///   -resetState YES    wipe key, caches, downloads and defaults before launch
///   env STREAMER_API_KEY   saved to the Keychain when no key is stored
struct DebugLaunchOptions {
    enum Screen: String {
        case onboarding, library, playlist, nowPlaying, upNext, search, settings
    }

    let demoLibrary: Bool
    let openScreen: Screen?
    let resetState: Bool
    let apiKey: String?

    static let current = DebugLaunchOptions(arguments: UserDefaults.standard,
                                            environment: ProcessInfo.processInfo.environment)

    init(arguments: UserDefaults, environment: [String: String]) {
        demoLibrary = arguments.bool(forKey: "demoLibrary")
        openScreen = arguments.string(forKey: "openScreen").flatMap(Screen.init(rawValue:))
        resetState = arguments.bool(forKey: "resetState")
        let key = environment["STREAMER_API_KEY"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        apiKey = (key?.isEmpty ?? true) ? nil : key
    }

    /// Deletes everything the app stores, as if freshly installed.
    static func wipeState(keys: SecretStore) {
        try? keys.delete("driveAPIKey")
        try? keys.delete("googleClientID")
        try? keys.delete("googleRefreshToken")
        let fm = FileManager.default
        for dir in [FileManager.SearchPathDirectory.applicationSupportDirectory, .cachesDirectory] {
            if let url = fm.urls(for: dir, in: .userDomainMask).first,
               let items = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil) {
                items.forEach { try? fm.removeItem(at: $0) }
            }
        }
        if let domain = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: domain)
        }
    }

    /// Three playlists × six tracks with made-up names; ids start with "demo-".
    static func demoLibrary() -> Library {
        let artists = ["Nova Lane", "The Paper Kites", "Kaito", "Mira Sol", "Echo Park", "Lumen"]
        let names = ["Morning Drive", "Late Night Focus", "Weekend Mix"]
        let titles = ["Golden Hour", "Paper Planes", "Midnight City Lights", "Slow Tide",
                      "Northern Skies", "Coffee & Rain"]
        let playlists = names.enumerated().map { p, name in
            Playlist(id: "demo-playlist-\(p)", name: name,
                     tracks: titles.enumerated().map { i, title in
                         Track(id: "demo-\(p)-\(i)", fileName: "\(i + 1) \(title).mp3", mimeType: "audio/mpeg",
                               size: 4_000_000, title: title, artist: artists[(i + p) % artists.count],
                               trackNumber: i + 1, duration: 30, hasArtwork: false, metadataLoaded: true)
                     },
                     isRoot: false)
        }
        // Songs sitting directly in the connected folder.
        let loose = ["Open Road", "First Light"].enumerated().map { i, title in
            Track(id: "demo-root-\(i)", fileName: "\(title).mp3", mimeType: "audio/mpeg", size: 4_000_000,
                  title: title, artist: artists[i], trackNumber: nil, duration: 30,
                  hasArtwork: false, metadataLoaded: true)
        }
        let root = Playlist(id: "demo-root", name: "Demo Music", tracks: loose, isRoot: true)
        return Library(rootFolderID: "demo-root", rootName: "Demo Music",
                       playlists: [root] + playlists, scannedAt: .now)
    }

    /// A 30-second silent WAV so demo tracks "play" without any network.
    static let silentAudioURL: URL = {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("streamer-demo-silence.wav")
        guard !FileManager.default.fileExists(atPath: url.path) else { return url }
        let sampleRate: UInt32 = 8_000, seconds: UInt32 = 30
        let dataSize = sampleRate * seconds * 2
        var header = Data()
        func append<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { header.append(contentsOf: $0) } }
        header.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36 + dataSize))
        header.append(contentsOf: Array("WAVE".utf8)); header.append(contentsOf: Array("fmt ".utf8))
        append(UInt32(16)); append(UInt16(1)); append(UInt16(1))            // PCM, mono
        append(sampleRate); append(sampleRate * 2); append(UInt16(2)); append(UInt16(16))
        header.append(contentsOf: Array("data".utf8)); append(dataSize)
        try? (header + Data(count: Int(dataSize))).write(to: url)
        return url
    }()
}
#endif
