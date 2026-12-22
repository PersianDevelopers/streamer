import SwiftUI

/// The songs that will play after the current one.
struct UpNextView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let player = model.player
        let upNext = player.queue?.upNext ?? []
        VStack(alignment: .leading, spacing: 8) {
            Text("Playing Next")
                .font(.headline)
            if upNext.isEmpty {
                Text("Nothing up next")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(Array(upNext.enumerated()), id: \.offset) { _, track in
                    Button {
                        player.jump(to: track)
                    } label: {
                        TrackRow(track: track, isCurrent: false, isPlaying: false)
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Color.clear)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
    }
}
