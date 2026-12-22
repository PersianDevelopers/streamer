import SwiftUI

/// First screen of onboarding: app icon, three feature rows and Continue.
struct WelcomeView: View {
    let continueAction: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            Image(uiImage: appIconImage)
                .resizable()
                .frame(width: 96, height: 96)
                .clipShape(.rect(cornerRadius: 22))

            Text("Welcome to Streamer")
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
                .padding(.top, 16)

            VStack(alignment: .leading, spacing: 20) {
                FeatureRow(symbol: "folder.fill",
                           title: "Your Folders Are Playlists",
                           text: "Each folder in your Google Drive music folder becomes a playlist.")
                FeatureRow(symbol: "play.circle.fill",
                           title: "Keep Listening",
                           text: "Music plays in the background, on the Lock Screen, and in CarPlay.")
                FeatureRow(symbol: "arrow.down.circle.fill",
                           title: "Listen Offline",
                           text: "Download playlists to play them without a connection.")
            }
            .padding(.top, 32)

            Spacer()

            Button("Continue", action: continueAction)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .frame(maxWidth: .infinity)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private var appIconImage: UIImage {
    if let bundled = UIImage(named: "WelcomeIcon") { return bundled }
    return UIImage(systemName: "music.note")!
}

private struct FeatureRow: View {
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 30))
                .foregroundStyle(.tint)
                .frame(width: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

#Preview("WelcomeView") {
    WelcomeView(continueAction: {})
}