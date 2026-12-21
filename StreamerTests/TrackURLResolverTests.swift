import Foundation
import Testing

@testable import Streamer

struct TrackURLResolverTests {
    @Test func resolverPrefersLocalFile() {
        let t = Track.fixture(id: "F1")
        let local = URL(fileURLWithPath: "/tmp/F1.mp3")
        let s = TrackURLResolver(apiKey: { "K" }, bundleID: "com.x", localURL: { _ in local }).source(for: t)
        #expect(s == PlaybackSource(url: local, headers: [:]))
    }

    @Test func resolverUsesAPIMediaWithHeaders() {
        let r = TrackURLResolver(apiKey: { "K" }, bundleID: "com.x", localURL: { _ in nil })
        let s = r.source(for: Track.fixture(id: "F1"))
        #expect(s.url.absoluteString == "https://www.googleapis.com/drive/v3/files/F1?alt=media&supportsAllDrives=true&key=K")
        #expect(s.headers == ["X-Ios-Bundle-Identifier": "com.x"])
        #expect(!s.url.absoluteString.contains("usercontent"))
    }
}