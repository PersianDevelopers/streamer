import SwiftUI

/// The connected folder's contents: its subfolders as playlist cards, then
/// the songs that sit directly in it.
struct LibraryView: View {
    @Environment(AppModel.self) private var model

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 16)]

    var body: some View {
        content
            .navigationTitle("Library")
            .navigationDestination(for: String.self) { PlaylistDetailView(playlistID: $0) }
    }

    @ViewBuilder
    private var content: some View {
        let library = model.library.library
        let folders = library?.playlists.filter { !$0.isRoot } ?? []
        let rootSongs = library?.playlists.first(where: \.isRoot)
        if library != nil, folders.isEmpty, rootSongs?.tracks.isEmpty ?? true {
            ScrollView {
                ContentUnavailableView(
                    "No Music Yet", systemImage: "music.note.list",
                    description: Text("Add MP3 files or folders of MP3s to your Drive music folder, then pull to refresh."))
                    .padding(.top, 80)
            }
            .refreshable { await model.library.refresh() }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let library {
                        Text(subtitle(library.rootName, folders: folders.count,
                                      songs: rootSongs?.tracks.count ?? 0))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    if library == nil || !folders.isEmpty {
                        LazyVGrid(columns: columns, spacing: 20) {
                            if library != nil {
                                ForEach(folders) { playlist in
                                    NavigationLink(value: playlist.id) {
                                        PlaylistCard(playlist: playlist)
                                    }
                                    .buttonStyle(.plain)
                                }
                            } else {
                                ForEach(0..<6, id: \.self) { _ in
                                    PlaylistCard(playlist: .placeholder)
                                        .redacted(reason: .placeholder)
                                }
                            }
                        }
                    }
                    if let rootSongs, !rootSongs.tracks.isEmpty {
                        SongsSection(playlist: rootSongs, showsHeading: !folders.isEmpty)
                    }
                }
                .padding(16)
            }
            .refreshable { await model.library.refresh() }
        }
    }

    /// "Mp3 · 3 Playlists · 2 Songs", leaving out whichever is zero.
    private func subtitle(_ name: String, folders: Int, songs: Int) -> String {
        var parts = [name]
        if folders > 0 { parts.append(countLabel(folders, "Playlist")) }
        if songs > 0 { parts.append(countLabel(songs, "Song")) }
        return parts.joined(separator: " · ")
    }
}

/// Songs that sit directly in the connected folder, with Play / Shuffle.
private struct SongsSection: View {
    let playlist: Playlist
    let showsHeading: Bool
    @Environment(AppModel.self) private var model

    var body: some View {
        let player = model.player
        VStack(alignment: .leading, spacing: 12) {
            if showsHeading {
                Text("Songs")
                    .font(.title2.bold())
                    .padding(.top, 8)
                    .accessibilityAddTraits(.isHeader)
            }
            HStack(spacing: 12) {
                Button {
                    player.play(playlist: playlist, startAt: 0, shuffle: false)
                } label: {
                    Label("Play", systemImage: "play.fill").frame(maxWidth: .infinity)
                }
                Button {
                    player.play(playlist: playlist, startAt: 0, shuffle: true)
                } label: {
                    Label("Shuffle", systemImage: "shuffle").frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.large)

            LazyVStack(spacing: 0) {
                ForEach(playlist.tracks) { track in
                    let isCurrent = player.playlistID == playlist.id && player.currentTrack?.id == track.id
                    Button {
                        player.play(track: track, in: playlist)
                    } label: {
                        TrackRow(track: track, isCurrent: isCurrent, isPlaying: isCurrent && player.isPlaying,
                                 isDownloaded: model.downloads.isDownloaded(track.id))
                            .padding(.vertical, 6)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Plays this song")
                    .contextMenu {
                        if player.currentTrack != nil {
                            Button("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward") {
                                player.playNext(track)
                            }
                        }
                    }
                    if track.id != playlist.tracks.last?.id {
                        Divider().padding(.leading, 60)
                    }
                }
            }
        }
    }
}

/// "1 Song", "24 Songs".
func countLabel(_ count: Int, _ noun: String) -> String {
    "\(count) \(noun)\(count == 1 ? "" : "s")"
}

/// "4:05" or "1:02:03".
func formatTime(_ seconds: TimeInterval) -> String {
    let total = Int(seconds.rounded(.down))
    let h = total / 3600, m = (total % 3600) / 60, s = total % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
}

extension Playlist {
    static let placeholder = Playlist(id: "placeholder", name: "Playlist name", tracks: [], isRoot: false)
}

#Preview("LibraryView") {
    NavigationStack { LibraryView() }
        .environment(AppModel.shared)
}
