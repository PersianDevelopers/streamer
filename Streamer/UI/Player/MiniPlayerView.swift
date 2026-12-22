import SwiftUI

/// The compact player above the tab bar. Tapping it opens Now Playing.
struct MiniPlayerView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let track = model.player.currentTrack {
            row(track)
        }
    }

    @ViewBuilder
    private func row(_ track: Track) -> some View {
        let player = model.player
        let content = HStack(spacing: 12) {
            Button {
                model.isNowPlayingPresented = true
            } label: {
                HStack(spacing: 12) {
                    CoverArtView(trackIDs: [track.id], seed: track.id, cornerRadius: Theme.Radius.row)
                        .frame(width: 40, height: 40)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(track.title)
                            .font(.subheadline)
                            .lineLimit(1)
                        if let artist = track.artist {
                            Text(artist)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Now Playing")
            .accessibilityValue([track.title, track.artist].compactMap(\.self).joined(separator: ", "))
            .accessibilityHint("Opens the player")

            Group {
                if player.isBuffering {
                    ProgressView()
                        .frame(width: 44, height: 44)
                } else {
                    Button {
                        player.togglePlayPause()
                    } label: {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title3)
                            .contentTransition(.symbolEffect(.replace))
                            .frame(width: 44, height: 44)
                            .contentShape(.rect)
                    }
                    .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
                }
            }
            Button {
                player.next()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.title3)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .accessibilityLabel("Next Track")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 12)
        .frame(height: 56)
        .sensoryFeedback(.impact(weight: .light), trigger: player.isPlaying)

        if #available(iOS 26.0, *) {
            content   // the system bottom accessory supplies the glass
        } else {
            VStack(spacing: 0) {
                Divider()
                content
            }
            .background(.bar)
        }
    }
}
