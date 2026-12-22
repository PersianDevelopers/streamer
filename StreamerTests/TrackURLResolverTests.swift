import Foundation
import Testing

@testable import Streamer

struct TrackURLResolverTests {
    @Test func resolverPrefersLocalFile() {
        let t = Track.fixture(id: "F1")
        let local = URL(fileURLWithPath: "/tmp/F1.mp3")
        let s = TrackURLResolver(token: { "T" }, localURL: { _ in local }).source(for: t)
        #expect(s == PlaybackSource(url: local, headers: [:]))
    }

    @Test func resolverUsesAPIMediaWithToken() {
        let s = TrackURLResolver(token: { "T" }, localURL: { _ in nil }).source(for: Track.fixture(id: "F1"))
        #expect(s.url.absoluteString == "https://www.googleapis.com/drive/v3/files/F1?alt=media&supportsAllDrives=true")
        #expect(s.headers == ["Authorization": "Bearer T"])
        #expect(!s.url.absoluteString.contains("usercontent"))
    }
}
