import Foundation

enum RemotePantryDBLoader {
    // TODO: Replace this placeholder with the hosted, versioned pantry JSON URL.
    static let RAFE_DB_URL = "https://<your-cdn>/rafe/db/v1.json"

    private static let remoteDataKey = "rafe.db.remote"
    private static let versionKey = "rafe.db.version"
    private static let startLock = NSLock()
    private static var didStart = false
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 3
        configuration.timeoutIntervalForResource = 3
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }()

    static func fetchAtLaunch() {
        startLock.lock()
        let shouldStart = !didStart
        didStart = true
        startLock.unlock()
        guard shouldStart else { return }

        LocalPantryDB.clearRemote()
        Task.detached(priority: .utility) {
            await fetch()
        }
    }

    private static func fetch() async {
        guard !RAFE_DB_URL.contains("<your-cdn>"),
              let url = URL(string: RAFE_DB_URL) else { return }

        var request = URLRequest(url: url, timeoutInterval: 3)
        if let etag = UserDefaults.standard.string(forKey: versionKey), isETag(etag) {
            request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }

        do {
            let (data, response) = try await session.data(for: request)
            guard let response = response as? HTTPURLResponse else { return }
            if response.statusCode == 304 {
                guard let cached = UserDefaults.standard.data(forKey: remoteDataKey) else { return }
                let etag = UserDefaults.standard.string(forKey: versionKey)
                _ = LocalPantryDB.installRemoteJSON(cached, version: etag)
                return
            }
            guard response.statusCode == 200 else { return }
            let etag = response.value(forHTTPHeaderField: "ETag")
            guard LocalPantryDB.installRemoteJSON(data, version: etag) else {
                LocalPantryDB.clearRemote()
                return
            }
            UserDefaults.standard.set(data, forKey: remoteDataKey)
            UserDefaults.standard.set(etag ?? "remote", forKey: versionKey)
        } catch {
            LocalPantryDB.clearRemote()
        }
    }

    private static func isETag(_ value: String) -> Bool {
        value.hasPrefix("\"") || value.hasPrefix("W/\"")
    }
}
