import SwiftUI

/// Colors, corner radii and other constants shared by every screen.
enum Theme {
    /// Cover art colors; the track id hashes to a stable pick.
    static let coverColors: [Color] = [.red, .orange, .yellow, .green, .mint, .teal,
                                       .cyan, .blue, .indigo, .purple, .pink]

    /// djb2 hash of the seed, stable across launches.
    static func coverColor(for seed: String) -> Color {
        var hash: UInt64 = 5381
        for byte in seed.utf8 {
            hash = hash &* 33 &+ UInt64(byte)
        }
        return coverColors[Int(hash % UInt64(coverColors.count))]
    }

    enum Radius {
        static let row = 6.0
        static let card = 10.0
        static let hero = 12.0
        static let nowPlaying = 14.0
    }
}