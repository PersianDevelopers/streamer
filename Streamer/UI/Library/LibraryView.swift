import SwiftUI

/// Minimal library grid until Task 11 builds the full screen.
struct LibraryView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 16)], spacing: 20) {
                ForEach(model.library.library?.playlists ?? []) { playlist in
                    VStack(alignment: .leading, spacing: 6) {
                        CoverArtView(trackIDs: playlist.tracks.map(\.id),
                                     seed: playlist.id,
                                     cornerRadius: Theme.Radius.card)
                        Text(playlist.name)
                            .font(.subheadline)
                            .lineLimit(1)
                        Text("\(playlist.tracks.count) Songs")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(16)
        }
        .navigationTitle("Library")
    }
}