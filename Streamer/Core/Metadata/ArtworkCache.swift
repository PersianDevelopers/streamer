import UIKit
import CoreImage

/// Two-level artwork cache: an in-memory `NSCache` in front of JPEG files on
/// disk, keyed by track id. Stored images are downscaled to 600 px max side
/// (enough for 240 pt heroes at 3x with headroom).
final class ArtworkCache: @unchecked Sendable {
    private let directory: URL
    private let cache = NSCache<NSString, UIImage>()

    init(directory: URL) {
        self.directory = directory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    /// Memory first, then disk.
    func image(for trackID: String) -> UIImage? {
        if let cached = cache.object(forKey: trackID as NSString) {
            return cached
        }
        let url = fileURL(for: trackID)
        guard let data = try? Data(contentsOf: url),
              let stored = UIImage(data: data) else { return nil }
        // Art saved before trimming existed gets trimmed on first read.
        let image = ArtworkTrimmer.trimmed(stored)
        cache.setObject(image, forKey: trackID as NSString)
        return image
    }

    /// Decodes `data`, downscales to at most 600 px on the long side and writes
    /// JPEG (0.85) to disk. Returns false when there was no usable image.
    @discardableResult
    func store(_ data: Data, for trackID: String) -> Bool {
        guard let source = UIImage(data: data) else { return false }
        let image = ArtworkTrimmer.trimmed(downscaled(source))
        cache.setObject(image, forKey: trackID as NSString)
        guard let jpeg = image.jpegData(compressionQuality: 0.85) else { return false }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try jpeg.write(to: fileURL(for: trackID), options: .atomic)
            return true
        } catch {
            return false
        }
    }

    func removeAll() {
        cache.removeAllObjects()
        try? FileManager.default.removeItem(at: directory)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func diskSize() -> Int64 {
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }
        var total: Int64 = 0
        for case let url as URL in enumerator {
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            total += Int64(size)
        }
        return total
    }

    private func fileURL(for trackID: String) -> URL {
        directory.appendingPathComponent("\(trackID).jpg")
    }

    private func downscaled(_ image: UIImage) -> UIImage {
        let maxSide: CGFloat = 600
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxSide, longest > 0 else { return image }
        let scale = maxSide / longest
        let target = CGSize(width: size.width * scale, height: size.height * scale)

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = image.scale
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }
}