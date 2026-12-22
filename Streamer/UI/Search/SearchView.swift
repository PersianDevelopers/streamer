import SwiftUI

/// Finds songs, artists and playlists across the whole Drive folder.
struct SearchView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""

    var body: some View {
        results
            .navigationTitle("Search")
            .searchable(text: $query, prompt: "Songs, Artists, Playlists")
            .navigationDestination(for: String.self) { PlaylistDetailView(playlistID: $0) }
    }

    @ViewBuilder
    private var results: some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let playlists = model.library.library?.playlists ?? []
        if term.isEmpty {
            ContentUnavailableView("Search Your Music", systemImage: "magnifyingglass",
                                   description: Text("Find songs, artists, and playlists in your Drive folder."))
        } else {
            let matchingPlaylists = playlists.filter { $0.name.localizedStandardContains(term) }
            let matchingSongs: [(Track, Playlist)] = playlists.flatMap { playlist in
                playlist.tracks
                    .filter { track in
                        track.title.localizedStandardContains(term)
                            || (track.artist?.localizedStandardContains(term) ?? false)
                            || track.fileName.localizedStandardContains(term)
                    }
                    .map { ($0, playlist) }
            }
            if matchingPlaylists.isEmpty && matchingSongs.isEmpty {
                ContentUnavailableView.search(text: term)
            } else {
                List {
                    if !matchingPlaylists.isEmpty {
                        Section("Playlists") {
                            ForEach(matchingPlaylists) { playlist in
                                NavigationLink(value: playlist.id) {
                                    HStack(spacing: 12) {
                                        CoverArtView(trackIDs: playlist.tracks.map(\.id), seed: playlist.id,
                                                     cornerRadius: Theme.Radius.row)
                                            .frame(width: 48, height: 48)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(playlist.name).lineLimit(1)
                                            Text(countLabel(playlist.tracks.count, "Song"))
                                                .font(.subheadline)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    if !matchingSongs.isEmpty {
                        Section("Songs") {
                            ForEach(matchingSongs, id: \.0.id) { track, playlist in
                                let player = model.player
                                let isCurrent = player.currentTrack?.id == track.id
                                Button {
                                    player.play(track: track, in: playlist)
                                } label: {
                                    TrackRow(track: track, isCurrent: isCurrent,
                                             isPlaying: isCurrent && player.isPlaying)
                                }
                                .buttonStyle(.plain)
                                .accessibilityHint("Plays this song")
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
    }
}
