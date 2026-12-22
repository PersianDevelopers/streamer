import Foundation

protocol DriveFetching: Sendable {
    func folder(id: String, resourceKey: String?) async throws -> DriveFile
    func children(of folderID: String, resourceKey: String?) async throws -> [DriveFile]
}

struct DriveClient: DriveFetching {
    private let auth: @Sendable () -> DriveAuth
    private let bundleID: String
    private let http: HTTPClient
    private let sleep: @Sendable (Duration) async throws -> Void

    private let folderFields = "id,name,mimeType,size,modifiedTime"
    private let listFields = "nextPageToken,files(id,name,mimeType,size,modifiedTime)"

    init(auth: @escaping @Sendable () -> DriveAuth,
         bundleID: String,
         http: HTTPClient,
         sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.auth = auth
        self.bundleID = bundleID
        self.http = http
        self.sleep = sleep
    }

    init(apiKey: @escaping @Sendable () -> String, bundleID: String, http: HTTPClient,
         sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.init(auth: { .apiKey(apiKey()) }, bundleID: bundleID, http: http, sleep: sleep)
    }

    init(apiKey: String, bundleID: String, http: HTTPClient,
         sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.init(auth: { .apiKey(apiKey) }, bundleID: bundleID, http: http, sleep: sleep)
    }

    // MARK: - DriveFetching

    func folder(id: String, resourceKey: String?) async throws -> DriveFile {
        var components = baseComponents(path: "/drive/v3/files/\(id)")
        components.queryItems = [
            URLQueryItem(name: "fields", value: "id,name,mimeType"),
            URLQueryItem(name: "supportsAllDrives", value: "true"),
        ] + (try authQueryItems())
        let data = try await perform(components.url!, resourceKey: resourceKey.map { (id, $0) })
        do {
            return try JSONDecoder.driveFile.decode(DriveFile.self, from: data)
        } catch {
            throw DriveError.decoding
        }
    }

    func children(of folderID: String, resourceKey: String?) async throws -> [DriveFile] {
        var collected: [DriveFile] = []
        var pageToken: String?

        repeat {
            var components = baseComponents(path: "/drive/v3/files")
            var queryItems = [
                URLQueryItem(name: "q", value: "'\(folderID)' in parents and trashed=false"),
                URLQueryItem(name: "fields", value: listFields),
                URLQueryItem(name: "pageSize", value: "1000"),
                URLQueryItem(name: "orderBy", value: "folder,name"),
                URLQueryItem(name: "supportsAllDrives", value: "true"),
                URLQueryItem(name: "includeItemsFromAllDrives", value: "true"),
            ] + (try authQueryItems())
            if let pageToken {
                queryItems.append(URLQueryItem(name: "pageToken", value: pageToken))
            }
            components.queryItems = queryItems

            let data = try await perform(components.url!, resourceKey: resourceKey.map { (folderID, $0) })
            let page: DriveFileList
            do {
                page = try JSONDecoder.driveFile.decode(DriveFileList.self, from: data)
            } catch {
                throw DriveError.decoding
            }
            collected.append(contentsOf: page.files)
            pageToken = page.nextPageToken
        } while pageToken != nil

        return collected
    }

    // MARK: - Request plumbing

    private func currentAuth() throws -> DriveAuth {
        let auth = auth()
        guard auth.isUsable else { throw DriveError.invalidAPIKey }
        return auth
    }

    private func authQueryItems() throws -> [URLQueryItem] {
        guard let key = try currentAuth().queryKey else { return [] }
        return [URLQueryItem(name: "key", value: key)]
    }

    private func baseComponents(path: String) -> URLComponents {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "www.googleapis.com"
        components.path = path
        return components
    }

    /// Sends one request, retrying rate limits up to 3 times (1 s, 2 s, 4 s).
    private func perform(_ url: URL, resourceKey: (id: String, key: String)?) async throws -> Data {
        var request = URLRequest(url: url)
        try currentAuth().headers(bundleID: bundleID).forEach { request.setValue($1, forHTTPHeaderField: $0) }
        if let resourceKey {
            request.setValue("\(resourceKey.id)/\(resourceKey.key)", forHTTPHeaderField: "X-Goog-Drive-Resource-Keys")
        }

        var backoff: Duration = .seconds(1)
        for attempt in 0...3 {
            let (data, response) = try await http.send(request)
            switch map(status: response.statusCode, body: data) {
            case nil:
                return data
            case .rateLimited where attempt < 3:
                try await sleep(backoff)
                backoff = backoff * 2
            default:
                let error = map(status: response.statusCode, body: data) ?? .http(response.statusCode)
                throw error
            }
        }
        throw DriveError.rateLimited
    }

    /// Asks Drive for the first 2 bytes of a file to learn why streaming it
    /// failed. Returns nil when the file is downloadable right now.
    func probeMedia(fileID: String) async -> DriveError? {
        let auth: DriveAuth
        do { auth = try currentAuth() } catch { return .invalidAPIKey }
        var request = URLRequest(url: DriveURLs.media(fileID: fileID, auth: auth))
        request.setValue("bytes=0-1", forHTTPHeaderField: "Range")
        auth.headers(bundleID: bundleID).forEach { request.setValue($1, forHTTPHeaderField: $0) }
        do {
            let (data, response) = try await http.send(request)
            return map(status: response.statusCode, body: data)
        } catch let error as DriveError {
            return error
        } catch {
            return .network
        }
    }

    private func map(status: Int, body: Data) -> DriveError? {
        let text = String(decoding: body, as: UTF8.self)
        let lowered = text.lowercased()
        // Google's anti-automation page is HTML titled "Sorry...".
        if status == 403 || status == 429,
           lowered.contains("<html") && lowered.contains("sorry") {
            return .temporarilyBlocked
        }

        switch status {
        case 200..<300:
            return nil
        case 400:
            if lowered.contains("api key not valid") { return .invalidAPIKey }
            return .http(status)
        case 403:
            if lowered.contains("keyinvalid") || lowered.contains("iprefererblocked")
                || (lowered.contains("forbidden") && lowered.contains("api key")) {
                return .invalidAPIKey
            }
            if lowered.contains("downloadquotaexceeded") {
                return .temporarilyBlocked
            }
            if lowered.contains("userratelimitexceeded") || lowered.contains("ratelimitexceeded") {
                return .rateLimited
            }
            return .http(status)
        case 401:
            return .signInExpired
        case 404:
            return .folderNotAccessible
        case 429:
            return .rateLimited
        default:
            return .http(status)
        }
    }
}