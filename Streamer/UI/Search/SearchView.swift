import SwiftUI

/// Minimal search screen until Task 13 builds the full flow.
struct SearchView: View {
    @State private var query = ""

    var body: some View {
        List {
            Text("Search Your Music")
                .foregroundStyle(.secondary)
        }
        .navigationTitle("Search")
        .searchable(text: $query, prompt: "Songs, Artists, Playlists")
    }
}