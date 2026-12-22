import Foundation

enum DriveURLs {
    /// The only stream/download URL in the app (also used for AVPlayer, downloads and metadata).
    static func media(fileID: String, auth: DriveAuth) -> URL {
        media(fileID: fileID, apiKey: auth.queryKey)
    }

    /// `apiKey` nil (signed in) leaves the key out; the token goes in a header.
    static func media(fileID: String, apiKey: String?) -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "www.googleapis.com"
        components.path = "/drive/v3/files/\(fileID)"
        components.queryItems = [
            URLQueryItem(name: "alt", value: "media"),
            URLQueryItem(name: "supportsAllDrives", value: "true"),
        ]
        if let apiKey {
            components.queryItems?.append(URLQueryItem(name: "key", value: apiKey))
        }
        return components.url!
    }

    static func headers(bundleID: String) -> [String: String] {
        ["X-Ios-Bundle-Identifier": bundleID]
    }
}