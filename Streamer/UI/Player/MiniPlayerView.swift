import SwiftUI

/// Minimal mini player until Task 12 builds the full row.
struct MiniPlayerView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let track = model.player.currentTrack {
            HStack(spacing: 12) {
                CoverArtView(trackIDs: [track.id], seed: track.id, cornerRadius: Theme.Radius.row)
                    .frame(width: 40, height: 40)
                Text(track.title)
                    .font(.subheadline)
                    .lineLimit(1)
                Spacer()
                Button {
                    model.player.togglePlayPause()
                } label: {
                    Image(systemName: model.player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.title3)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 56)
        }
    }
}