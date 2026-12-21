import Testing

@testable import Streamer

struct DriveLinkTests {
    @Test func parsesUserLink() {
        let link = DriveLink.parse("https://drive.google.com/drive/folders/1WK_SNOwZZfY_LCYw3v3cPd5Yhd5u5kzw?usp=sharing")
        #expect(link == DriveLink(folderID: "1WK_SNOwZZfY_LCYw3v3cPd5Yhd5u5kzw", resourceKey: nil))
    }

    @Test func parsesAccountScopedLinkWithResourceKey() {
        let link = DriveLink.parse(" https://drive.google.com/drive/u/1/folders/0B_abcdefghijk?resourcekey=0-XYZ \n")
        #expect(link == DriveLink(folderID: "0B_abcdefghijk", resourceKey: "0-XYZ"))
    }

    @Test func parsesOpenIdAndBareID() {
        #expect(DriveLink.parse("https://drive.google.com/open?id=1WK_SNOwZZfY_LCYw3v3cPd5Yhd5u5kzw")?.folderID == "1WK_SNOwZZfY_LCYw3v3cPd5Yhd5u5kzw")
        #expect(DriveLink.parse("1WK_SNOwZZfY_LCYw3v3cPd5Yhd5u5kzw")?.folderID == "1WK_SNOwZZfY_LCYw3v3cPd5Yhd5u5kzw")
    }

    @Test func rejectsGarbage() {
        #expect(DriveLink.parse("") == nil)
        #expect(DriveLink.parse("hello world") == nil)
        #expect(DriveLink.parse("https://example.com/folders/") == nil)
    }
}