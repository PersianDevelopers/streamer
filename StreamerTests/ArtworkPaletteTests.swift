import Testing
import UIKit
@testable import Streamer

struct ArtworkPaletteTests {
    private func image(_ color: UIColor) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { context in
            color.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
    }

    private func brightness(_ color: UIColor) -> CGFloat {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return b
    }

    /// White text must stay readable on top of any artwork.
    @Test func lightArtworkGivesDarkBackground() throws {
        let color = try #require(ArtworkPalette.backgroundColor(of: image(.white)))
        #expect(brightness(color) <= 0.45)
    }

    @Test func blackArtworkIsNotPitchBlack() throws {
        let color = try #require(ArtworkPalette.backgroundColor(of: image(.black)))
        #expect(brightness(color) >= 0.18)
    }

    @Test func hueIsKept() throws {
        let color = try #require(ArtworkPalette.backgroundColor(of: image(.red)))
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        #expect(h < 0.05 || h > 0.95)
        #expect(s > 0.5)
    }
}
