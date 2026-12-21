import AVFoundation
import Foundation

/// What a track's ID3 metadata told us.
struct TrackMetadata: Equatable {
    var title: String?
    var artist: String?
    var duration: TimeInterval?
    var artworkData: Data?
}

/// Reads common metadata + duration from a track's asset. The asset comes from
/// `TrackURLResolver.makeAsset`, so it carries the Drive headers and a
/// downloaded file resolves identically to a streamed one.
actor MetadataLoader {
    func load(asset: AVURLAsset) async -> TrackMetadata? {
        do {
            async let durationTask = asset.load(.duration)
            async let itemsTask = asset.load(.commonMetadata)
            let (durationValue, items) = try await (durationTask, itemsTask)

            let seconds = durationValue.seconds
            let duration = seconds.isFinite && seconds > 0 ? seconds : nil

            var title: String?
            var artist: String?
            var artwork: Data?
            for item in items {
                switch item.commonKey {
                case .commonKeyTitle where title == nil:
                    title = try? await item.load(.stringValue)
                case .commonKeyArtist where artist == nil:
                    artist = try? await item.load(.stringValue)
                case .commonKeyArtwork where artwork == nil:
                    artwork = try? await item.load(.dataValue)
                default:
                    break
                }
            }

            return TrackMetadata(title: title, artist: artist, duration: duration, artworkData: artwork)
        } catch {
            return nil
        }
    }
}