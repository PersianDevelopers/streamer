import SwiftUI

/// Previous · play/pause · next.
struct PlayerControlsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let player = model.player
        HStack {
            control("backward.fill", label: "Previous Track", font: .title) { player.previous() }
            Spacer()
            Group {
                if player.isBuffering && !player.isPlaying {
                    ProgressView().controlSize(.large).frame(width: 72, height: 72)
                } else {
                    control(player.isPlaying ? "pause.fill" : "play.fill",
                            label: player.isPlaying ? "Pause" : "Play", font: .system(size: 48)) {
                        player.togglePlayPause()
                    }
                }
            }
            Spacer()
            control("forward.fill", label: "Next Track", font: .title) { player.next() }
        }
        .padding(.horizontal, 32)
    }

    private func control(_ symbol: String, label: String, font: Font,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(font)
                .contentTransition(.symbolEffect(.replace))
                .frame(minWidth: 72, minHeight: 72)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .sensoryFeedback(.impact(weight: .light), trigger: model.player.currentTrack?.id)
    }
}
