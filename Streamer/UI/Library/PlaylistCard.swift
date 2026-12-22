import SwiftUI

/// Grid card: square cover, name and song count, with a context menu.
struct PlaylistCard: View {
    let playlist: Playlist
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            CoverArtView(trackIDs: playlist.tracks.map(\.id), seed: playlist.id,
                         cornerRadius: Theme.Radius.card)
            Text(playlist.name)
                .font(.subheadline)
                .foregroundStyle(.primary)
                .lineLimit(1)
            Text(countLabel(playlist.tracks.count, "Song"))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the playlist")
        .contextMenu {
            Button("Play", systemImage: "play") {
                model.player.play(playlist: playlist, startAt: 0, shuffle: false)
            }
            Button("Shuffle", systemImage: "shuffle") {
                model.player.play(playlist: playlist, startAt: 0, shuffle: true)
            }
            PlaylistDownloadButton(playlist: playlist)
        } preview: {
            CoverArtView(trackIDs: playlist.tracks.map(\.id), seed: playlist.id,
                         cornerRadius: Theme.Radius.card)
                .frame(width: 240, height: 240)
                .environment(model)
        }
    }
}

/// "Download" / "Remove Download" menu item for a playlist.
struct PlaylistDownloadButton: View {
    let playlist: Playlist
    @Environment(AppModel.self) private var model

    var body: some View {
        let downloads = model.downloads
        if downloads.progress(for: playlist) != nil {
            Button("Stop Download", systemImage: "stop.circle", role: .destructive) {
                downloads.remove(playlist)
            }
        } else if playlist.tracks.contains(where: { downloads.isDownloaded($0.id) }) {
            Button("Remove Download", systemImage: "trash", role: .destructive) {
                downloads.remove(playlist)
            }
            if !downloads.isFullyDownloaded(playlist) {
                Button("Download Remaining", systemImage: "arrow.down.circle") {
                    downloads.download(playlist)
                }
            }
        } else {
            Button("Download", systemImage: "arrow.down.circle") {
                downloads.download(playlist)
            }
            .disabled(playlist.tracks.isEmpty)
        }
    }
}
