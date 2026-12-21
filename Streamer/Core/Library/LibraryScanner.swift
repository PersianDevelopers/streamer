import Foundation

struct LibraryScanner {
    private let drive: DriveFetching
    private let maxDepth: Int
    private let now: () -> Date

    init(drive: DriveFetching, maxDepth: Int = 3, now: @escaping () -> Date = Date.init) {
        self.drive = drive
        self.maxDepth = maxDepth
        self.now = now
    }

    func scan(_ link: DriveLink) async throws -> Library {
        let root = try await drive.folder(id: link.folderID, resourceKey: link.resourceKey)
        let rootName = root.name

        // Breadth-first walk: (folderID, depth, path segments below root).
        var frontier: [(id: String, depth: Int, path: [String])] = [(link.folderID, 0, [])]
        var discovered: [Playlist] = []
        var seenFolderIDs: Set<String> = [link.folderID]

        while !frontier.isEmpty {
            var next: [(id: String, depth: Int, path: [String])] = []

            try await withThrowingTaskGroup(of: (children: [DriveFile], folder: (String, Int, [String])).self) { group in
                // At most 4 concurrent `children` calls at a time.
                var inFlight = 0
                var nextEntry = frontier.startIndex

                func addMore() {
                    while inFlight < 4 && nextEntry < frontier.endIndex {
                        let entry = frontier[nextEntry]
                        nextEntry = frontier.index(after: nextEntry)
                        inFlight += 1
                        group.addTask {
                            let children = try await self.drive.children(of: entry.id, resourceKey: nil)
                            return (children, entry)
                        }
                    }
                }

                addMore()

                while let (children, entry) = try await group.next() {
                    inFlight -= 1
                    let (folderID, depth, path) = entry
                    let tracks = Self.tracks(from: children.filter { !$0.isFolder && $0.isAudio })
                    if !tracks.isEmpty {
                        let name = path.isEmpty ? rootName : path.joined(separator: " / ")
                        discovered.append(Playlist(id: folderID, name: name, tracks: tracks, isRoot: depth == 0))
                    }
                    if depth < maxDepth {
                        for child in children where child.isFolder && !seenFolderIDs.contains(child.id) {
                            seenFolderIDs.insert(child.id)
                            next.append((child.id, depth + 1, path + [child.name]))
                        }
                    }
                    addMore()
                }
            }

            frontier = next
        }

        var playlists = discovered
            .filter { !$0.isRoot }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        // Root playlist is always first, even when empty.
        let rootPlaylist = discovered.first(where: \.isRoot)
            ?? Playlist(id: link.folderID, name: rootName, tracks: [], isRoot: true)
        playlists.insert(rootPlaylist, at: 0)

        return Library(rootFolderID: link.folderID, rootName: rootName, playlists: playlists, scannedAt: now())
    }

    private static func tracks(from files: [DriveFile]) -> [Track] {
        files.map { file in
            let parsed = TrackNameParser.parse(fileName: file.name)
            return Track(
                id: file.id,
                fileName: file.name,
                mimeType: file.mimeType,
                size: file.size.flatMap(Int64.init),
                title: parsed.title,
                artist: parsed.artist,
                trackNumber: parsed.trackNumber,
                duration: nil,
                hasArtwork: false,
                metadataLoaded: false)
        }
        .sorted { lhs, rhs in
            let left = lhs.trackNumber ?? Int.max
            let right = rhs.trackNumber ?? Int.max
            if left != right { return left < right }
            return lhs.fileName.localizedStandardCompare(rhs.fileName) == .orderedAscending
        }
    }
}