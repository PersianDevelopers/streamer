import UIKit

/// Removes plain borders that YouTube-to-MP3 converters add around covers
/// (white letterbox bands, then a video frame's black side bars).
enum ArtworkTrimmer {
    /// Trims rows/columns that are all close to white or all close to black,
    /// repeating so nested bands go too. Returns the original image when
    /// nothing is trimmed or the result would be under 30% of a side.
    static func trimmed(_ image: UIImage) -> UIImage {
        guard let cgImage = image.cgImage else { return image }
        let width = cgImage.width, height = cgImage.height
        guard width > 2, height > 2 else { return image }

        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return image }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        func luma(_ x: Int, _ y: Int) -> Int {
            let i = (y * width + x) * 4
            return (Int(pixels[i]) * 3 + Int(pixels[i + 1]) * 6 + Int(pixels[i + 2])) / 10
        }
        // A line is a border if ≥ 97% of its pixels are near-white or near-black.
        func isBorder(_ count: Int, _ value: (Int) -> Int) -> Bool {
            var white = 0, black = 0
            for i in 0..<count {
                let v = value(i)
                if v >= 235 { white += 1 } else if v <= 20 { black += 1 }
            }
            let needed = count * 97 / 100
            return white >= needed || black >= needed
        }

        var top = 0, bottom = height - 1, left = 0, right = width - 1
        var changed = true
        while changed {
            changed = false
            let w = right - left + 1
            while top < bottom, isBorder(w, { luma(left + $0, top) }) { top += 1; changed = true }
            while bottom > top, isBorder(right - left + 1, { luma(left + $0, bottom) }) { bottom -= 1; changed = true }
            let h = bottom - top + 1
            while left < right, isBorder(h, { luma(left, top + $0) }) { left += 1; changed = true }
            while right > left, isBorder(bottom - top + 1, { luma(right, top + $0) }) { right -= 1; changed = true }
        }

        let cropWidth = right - left + 1, cropHeight = bottom - top + 1
        guard cropWidth < width || cropHeight < height,
              cropWidth * 10 >= width * 3, cropHeight * 10 >= height * 3,
              let cropped = cgImage.cropping(to: CGRect(x: left, y: top, width: cropWidth, height: cropHeight))
        else { return image }
        return UIImage(cgImage: cropped, scale: image.scale, orientation: image.imageOrientation)
    }
}
