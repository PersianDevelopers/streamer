import Testing
import UIKit
@testable import Streamer

struct ArtworkTrimmerTests {
    /// 300×300: white bands top/bottom → 300×169 black frame → 169×169 red cover.
    private func converterStyleArtwork() -> UIImage {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 300, height: 300), format: format).image { ctx in
            UIColor.white.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 300, height: 300))
            UIColor.black.setFill(); ctx.fill(CGRect(x: 0, y: 65, width: 300, height: 169))
            UIColor.red.setFill(); ctx.fill(CGRect(x: 65, y: 65, width: 169, height: 169))
        }
    }

    @Test func trimsWhiteThenBlackBorders() {
        let trimmed = ArtworkTrimmer.trimmed(converterStyleArtwork())
        let size = trimmed.size.applying(CGAffineTransform(scaleX: trimmed.scale, y: trimmed.scale))
        #expect(abs(size.width - 169) <= 3)
        #expect(abs(size.height - 169) <= 3)
    }

    @Test func leavesNormalArtworkAlone() {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let art = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 100), format: format).image { ctx in
            UIColor.blue.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
            UIColor.yellow.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 50, height: 50))
        }
        let trimmed = ArtworkTrimmer.trimmed(art)
        #expect(trimmed.size.width * trimmed.scale == 100)
        #expect(trimmed.size.height * trimmed.scale == 100)
    }

    @Test func neverTrimsAPlainImageToNothing() {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let plain = UIGraphicsImageRenderer(size: CGSize(width: 50, height: 50), format: format).image { ctx in
            UIColor.black.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 50, height: 50))
        }
        #expect(ArtworkTrimmer.trimmed(plain).size.width * ArtworkTrimmer.trimmed(plain).scale == 50)
    }
}
