import Foundation

struct DriveLink: Codable, Equatable {
    let folderID: String
    let resourceKey: String?

    /// Accepts `…/drive/folders/<ID>`, `…/drive/u/<n>/folders/<ID>`,
    /// `…/open?id=<ID>`, `…/embeddedfolderview?id=<ID>`, or a bare ID.
    static func parse(_ input: String) -> DriveLink? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return nil }

        if let url = URL(string: text), url.scheme != nil,
           let components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            let pathComponents = components.path.split(separator: "/").map(String.init)
            var id: String?
            if let index = pathComponents.lastIndex(of: "folders") {
                id = pathComponents[safe: index + 1]
            }
            if id == nil,
               let openID = components.queryItems?.first(where: { $0.name == "id" })?.value {
                id = openID
            }
            guard let folderID = id, isValidID(folderID) else { return nil }
            let resourceKey = components.queryItems?.first(where: { $0.name == "resourcekey" })?.value
            return DriveLink(folderID: folderID, resourceKey: resourceKey)
        }

        if isValidID(text) {
            return DriveLink(folderID: text, resourceKey: nil)
        }
        return nil
    }

    private static func isValidID(_ candidate: String) -> Bool {
        let regex = try! NSRegularExpression(pattern: "^[A-Za-z0-9_-]{10,}$")
        let range = NSRange(candidate.startIndex..<candidate.endIndex, in: candidate)
        return regex.firstMatch(in: candidate, range: range) != nil
    }
}

private extension Collection {
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}