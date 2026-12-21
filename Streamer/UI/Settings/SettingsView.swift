import SwiftUI

/// Minimal settings screen until Task 13 builds the full flow.
struct SettingsView: View {
    var body: some View {
        List {
            Text("Settings")
                .foregroundStyle(.secondary)
        }
        .navigationTitle("Settings")
    }
}