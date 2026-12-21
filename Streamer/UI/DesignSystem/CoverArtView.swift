import SwiftUI

/// Square cover art for a playlist or track: the first cached artwork among
/// `trackIDs`, otherwise a deterministic color + music note.
struct CoverArtView: View {
    private let trackIDs: [String]
    private let seed: String
    private let cornerRadius: CGFloat
    @Environment(AppModel.self) private var model

    init(trackIDs: [String], seed: String, cornerRadius: CGFloat) {
        self.trackIDs = trackIDs
        self.seed = seed
        self.cornerRadius = cornerRadius
    }

    var body: some View {
        Group {
            if let image = cachedArtwork {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                fallback
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(.rect(cornerRadius: cornerRadius))
        .accessibilityHidden(true)
    }

    private var cachedArtwork: UIImage? {
        for id in trackIDs {
            if let image = model.artwork.image(for: id) { return image }
        }
        return nil
    }

    private var fallback: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let color = Theme.coverColor(for: seed)
            color.opacity(0.25)
                .overlay {
                    Image(systemName: "music.note")
                        .resizable()
                        .scaledToFit()
                        .frame(width: side * 0.35, height: side * 0.35)
                        .foregroundStyle(color)
                }
        }
    }
}

#Preview("CoverArtView") {
    HStack(spacing: 16) {
        CoverArtView(trackIDs: [], seed: "alpha", cornerRadius: Theme.Radius.card)
        CoverArtView(trackIDs: [], seed: "beta", cornerRadius: Theme.Radius.card)
        CoverArtView(trackIDs: [], seed: "gamma", cornerRadius: Theme.Radius.card)
    }
    .padding()
    .environment(AppModel.shared)
}