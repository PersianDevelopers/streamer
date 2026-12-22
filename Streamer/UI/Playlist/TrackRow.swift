import SwiftUI

/// One song: artwork, title, artist and either the playing indicator or the
/// duration. Reused by playlists, Search and Up Next.
struct TrackRow: View {
    let track: Track
    let isCurrent: Bool
    let isPlaying: Bool
    var isDownloaded = false

    var body: some View {
        HStack(spacing: 12) {
            CoverArtView(trackIDs: [track.id], seed: track.id, cornerRadius: Theme.Radius.row)
                .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .font(.body)
                    .foregroundStyle(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                    .lineLimit(1)
                if let artist = track.artist {
                    Text(artist)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if isDownloaded {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Downloaded")
            }
            if isCurrent {
                NowPlayingIndicator(isAnimating: isPlaying)
            } else if let duration = track.duration {
                Text(formatTime(duration))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityLabel([track.title, track.artist].compactMap(\.self).joined(separator: ", "))
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}
