import SwiftUI

/// The small animated waveform shown next to the currently playing row.
struct NowPlayingIndicator: View {
    private let isAnimating: Bool

    init(isAnimating: Bool) {
        self.isAnimating = isAnimating
    }

    var body: some View {
        Image(systemName: "waveform")
            .symbolEffect(.variableColor.iterative, isActive: isAnimating)
            .foregroundStyle(.tint)
            .accessibilityHidden(true)
    }
}

#Preview("NowPlayingIndicator") {
    HStack(spacing: 24) {
        NowPlayingIndicator(isAnimating: true)
        NowPlayingIndicator(isAnimating: false)
    }
    .font(.title2)
    .padding()
}