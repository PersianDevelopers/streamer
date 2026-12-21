import SwiftUI

/// Minimal Now Playing sheet until Task 12 builds the full screen.
struct NowPlayingView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let track = model.player.currentTrack {
            VStack(spacing: 24) {
                CoverArtView(trackIDs: [track.id], seed: track.id, cornerRadius: Theme.Radius.nowPlaying)
                Text(track.title)
                    .font(.title3.bold())
                    .lineLimit(1)
                if let artist = track.artist {
                    Text(artist)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}