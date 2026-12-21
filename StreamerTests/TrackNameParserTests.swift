import Testing

@testable import Streamer

struct TrackNameParserTests {
    @Test func userFile1() {
        #expect(TrackNameParser.parse(fileName: "Y2Mate.is - C C Catch - Strangers By Night Extended Cover Remix 2026 by CMM.mp3")
            == ParsedName(title: "Strangers By Night Extended Cover Remix 2026 by CMM", artist: "C C Catch", trackNumber: nil))
    }

    @Test func userFile2() {
        #expect(TrackNameParser.parse(fileName: "Y2Mate.is - Ecuador - Smile Remix.mp3")
            == ParsedName(title: "Smile Remix", artist: "Ecuador", trackNumber: nil))
    }

    @Test func trackNumberAndUnderscores() {
        #expect(TrackNameParser.parse(fileName: "03 - Daft_Punk - One_More_Time.m4a")
            == ParsedName(title: "One More Time", artist: "Daft Punk", trackNumber: 3))
        #expect(TrackNameParser.parse(fileName: "12. Intro.mp3") == ParsedName(title: "Intro", artist: nil, trackNumber: 12))
    }

    @Test func titleOnly() {
        #expect(TrackNameParser.parse(fileName: "Moonlight.flac") == ParsedName(title: "Moonlight", artist: nil, trackNumber: nil))
    }
}