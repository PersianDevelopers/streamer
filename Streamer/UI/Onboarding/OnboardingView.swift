import SwiftUI

/// Minimal onboarding shell until Task 10 builds the full flow.
struct OnboardingView: View {
    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "music.note")
                .font(.system(size: 64))
            Text("Welcome to Streamer")
                .font(.largeTitle.bold())
            Text("Connect a Google Drive folder to get started.")
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}