import Foundation

struct ParsedName: Equatable {
    var title: String
    var artist: String?
    var trackNumber: Int?
}

enum TrackNameParser {
    private static let junkPrefixes = ["y2mate.is - ", "y2mate.com - ", "y2mate - ", "ytmp3 - "]
    private static let trackNumberRegex = try! NSRegularExpression(pattern: #"^(\d{1,3})\s*(?:[-.)_]\s*|\s+)"#)

    static func parse(fileName: String) -> ParsedName {
        var text = fileName

        // 1. Remove the extension (last `.xxx` of 2–4 chars).
        if let dot = text.lastIndex(of: "."), text.distance(from: dot, to: text.endIndex) <= 5 {
            text = String(text[text.startIndex..<dot])
        }

        // 2. Remove junk prefixes, case-insensitive.
        for prefix in junkPrefixes where text.lowercased().hasPrefix(prefix) {
            text = String(text.dropFirst(prefix.count))
        }

        // 3. Underscores → spaces, collapse whitespace, trim.
        text = text.replacingOccurrences(of: "_", with: " ")
        text = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")

        // 4. Leading track number.
        var trackNumber: Int?
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        if let match = trackNumberRegex.firstMatch(in: text, range: range),
           let numberRange = Range(match.range(at: 1), in: text),
           let fullRange = Range(match.range, in: text) {
            trackNumber = Int(text[numberRange])
            text = String(text[fullRange.upperBound...])
        }

        // 5. Split `Artist - Title` at the first occurrence.
        var title: String?
        var artist: String?
        if let separator = text.range(of: " - ") {
            let left = String(text[text.startIndex..<separator.lowerBound]).trimmingCharacters(in: .whitespaces)
            let right = String(text[separator.upperBound...]).trimmingCharacters(in: .whitespaces)
            if !left.isEmpty && !right.isEmpty {
                artist = left
                title = right
            }
        }
        if title == nil {
            title = text.isEmpty ? nil : text
        }

        // 6. Fall back to the original file name without extension.
        if title == nil || title!.isEmpty {
            var fallback = fileName
            if let dot = fallback.lastIndex(of: "."), fallback.distance(from: dot, to: fallback.endIndex) <= 5 {
                fallback = String(fallback[fallback.startIndex..<dot])
            }
            title = fallback
        }

        return ParsedName(title: title!, artist: artist, trackNumber: trackNumber)
    }
}