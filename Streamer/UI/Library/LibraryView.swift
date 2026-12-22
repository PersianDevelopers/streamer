import SwiftUI

/// The playlist grid: one card per Drive folder that holds music.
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
        if let library, library.playlists.isEmpty {
            ScrollView {
                ContentUnavailableView(
                    "No Music Yet", systemImage: "music.note.list",
                    description: Text("Add MP3 files to folders inside your Drive music folder, then pull to refresh."))
                    .padding(.top, 80)
            }
            .refreshable { await model.library.refresh() }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let library {
                        Text("\(library.rootName) · \(countLabel(library.playlists.count, "Playlist"))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    LazyVGrid(columns: columns, spacing: 20) {
                        if let library {
                            ForEach(library.playlists) { playlist in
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
                .padding(16)
            }
            .refreshable { await model.library.refresh() }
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
