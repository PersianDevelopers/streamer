import Foundation

enum DriveURLs {
    /// The only stream/download URL in the app (also used for AVPlayer, downloads and metadata).
    static func media(fileID: String) -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "www.googleapis.com"
        components.path = "/drive/v3/files/\(fileID)"
        components.queryItems = [
            URLQueryItem(name: "alt", value: "media"),
            URLQueryItem(name: "supportsAllDrives", value: "true"),
        ]
        return components.url!
    }

    /// The signed-in account's token; empty when there is none yet (Drive
    /// then answers 401 and the caller renews the sign-in).
    static func headers(token: String?) -> [String: String] {
        guard let token, !token.isEmpty else { return [:] }
        return ["Authorization": "Bearer \(token)"]
    }
}
