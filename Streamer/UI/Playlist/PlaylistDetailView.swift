import SwiftUI

/// A playlist: hero cover, Play / Shuffle, and the songs.
struct PlaylistDetailView: View {
    let playlistID: String
    @Environment(AppModel.self) private var model

    var body: some View {
        if let playlist = model.library.library?.playlist(id: playlistID) {
            content(playlist)
        } else {
            ContentUnavailableView("Playlist Not Found", systemImage: "music.note.list",
                                   description: Text("This folder is no longer in your Drive music folder."))
        }
    }

    private func content(_ playlist: Playlist) -> some View {
        let player = model.player
        return List {
            header(playlist)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 16, trailing: 16))

            ForEach(playlist.tracks) { track in
                let isCurrent = player.playlistID == playlist.id && player.currentTrack?.id == track.id
                Button {
                    player.play(track: track, in: playlist)
                } label: {
                    TrackRow(track: track, isCurrent: isCurrent, isPlaying: isCurrent && player.isPlaying,
                             isDownloaded: model.downloads.isDownloaded(track.id))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Plays this song")
                .swipeActions(edge: .leading) {
                    if player.currentTrack != nil {
                        Button("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward") {
                            player.playNext(track)
                        }
                        .tint(.indigo)
                    }
                }
                .contextMenu {
                    PlaylistDownloadButton(playlist: playlist)
                    if player.currentTrack != nil {
                        Button("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward") {
                            player.playNext(track)
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle(playlist.name)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await model.library.refresh() }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Shuffle", systemImage: "shuffle") {
                        player.play(playlist: playlist, startAt: 0, shuffle: true)
                    }
                    PlaylistDownloadButton(playlist: playlist)
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .accessibilityLabel("More")
                }
            }
        }
    }

    private func header(_ playlist: Playlist) -> some View {
        VStack(spacing: 12) {
            CoverArtView(trackIDs: playlist.tracks.map(\.id), seed: playlist.id,
                         cornerRadius: Theme.Radius.hero)
                .frame(width: 240, height: 240)
                .accessibilityHidden(true)
            VStack(spacing: 4) {
                Text(playlist.name)
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
                if let progress = model.downloads.progress(for: playlist) {
                    VStack(spacing: 6) {
                        Text("Downloading \(progress.done) of \(progress.total)")
                        ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1)))
                            .frame(width: 160)
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                } else {
                    Text(summary(playlist))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 12) {
                Button {
                    model.player.play(playlist: playlist, startAt: 0, shuffle: false)
                } label: {
                    Label("Play", systemImage: "play.fill").frame(maxWidth: .infinity)
                }
                Button {
                    model.player.play(playlist: playlist, startAt: 0, shuffle: true)
                } label: {
                    Label("Shuffle", systemImage: "shuffle").frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(playlist.tracks.isEmpty)
        }
        .frame(maxWidth: .infinity)
    }

    /// "24 Songs, 1 Hour 12 Minutes" — time only when any duration is known.
    private func summary(_ playlist: Playlist) -> String {
        let songs = countLabel(playlist.tracks.count, "Song")
        let seconds = playlist.tracks.compactMap(\.duration).reduce(0, +)
        guard seconds > 0 else { return songs }
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = seconds >= 3600 ? [.hour, .minute] : [.minute]
        formatter.unitsStyle = .full
        formatter.zeroFormattingBehavior = .dropAll
        guard let time = formatter.string(from: max(seconds, 60)) else { return songs }
        return "\(songs), \(time.capitalized)"
    }
}
