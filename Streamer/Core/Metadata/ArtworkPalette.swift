import UIKit
import CoreImage

/// Average color of an artwork, used to tint the Now Playing background.
enum ArtworkPalette {
    private static let cache = NSCache<UIImage, UIColor>()

    /// The artwork's average colour, darkened so white text on top stays
    /// readable and nudged up so very dark art isn't flat black.
    static func backgroundColor(of image: UIImage) -> UIColor? {
        if let cached = cache.object(forKey: image) { return cached }
        guard let average = averageColor(of: image) else { return nil }
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        average.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        let color = UIColor(hue: hue,
                            saturation: min(saturation * 1.15, 1),
                            brightness: min(max(brightness * 0.6, 0.2), 0.42),
                            alpha: 1)
        cache.setObject(color, forKey: image)
        return color
    }

    static func averageColor(of image: UIImage) -> UIColor? {
        guard let ciImage = CIImage(image: image),
              ciImage.extent.width > 0, ciImage.extent.height > 0,
              let filter = CIFilter(name: "CIAreaAverage") else { return nil }
        let context = CIContext(options: nil)
        filter.setValue(ciImage, forKey: kCIInputImageKey)
        filter.setValue(CIVector(x: 0, y: 0, z: 1, w: 1), forKey: kCIInputExtentKey)
        guard let output = filter.outputImage else { return nil }

        var pixel = [UInt8](repeating: 0, count: 4)
        context.render(output,
                       toBitmap: &pixel,
                       rowBytes: 4,
                       bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                       format: .RGBA8,
                       colorSpace: CGColorSpaceCreateDeviceRGB())
        return UIColor(red: CGFloat(pixel[0]) / 255,
                       green: CGFloat(pixel[1]) / 255,
                       blue: CGFloat(pixel[2]) / 255,
                       alpha: CGFloat(pixel[3]) / 255)
    }
}