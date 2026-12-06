import Foundation

/// Talks to Strava's API for one signed-in athlete: refreshes the access token when it
/// expires, saves the new one, and turns HTTP failures into `StravaError`s.
actor StravaClient {
    private let config: StravaConfig
    private var session: StravaSession
    private let urlSession: URLSession
    private static let api = URL(string: "https://www.strava.com/api/v3/")!
    private static let tokenURL = URL(string: "https://www.strava.com/oauth/token")!

    init(config: StravaConfig, session: StravaSession, urlSession: URLSession = .shared) {
        self.config = config
        self.session = session
        self.urlSession = urlSession
    }

    // MARK: Signing in

    /// Reads the code from the address Strava sent the person back to, and checks they allowed
    /// reading activities.
    static func authorizationCode(from callback: URL) throws -> String {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        if value("error") != nil { throw StravaError.denied }
        guard let code = value("code"), !code.isEmpty else { throw StravaError.denied }
        let scopes = (value("scope") ?? "").split(separator: ",")
        guard scopes.contains("activity:read") || scopes.contains("activity:read_all") else {
            throw StravaError.missingScope
        }
        return code
    }

    /// Swaps the one-time code for a session.
    static func exchange(code: String, config: StravaConfig, urlSession: URLSession = .shared) async throws -> StravaSession {
        let data = try await postForm(tokenURL, [
            "client_id": config.clientID, "client_secret": config.clientSecret,
            "code": code, "grant_type": "authorization_code",
        ], urlSession: urlSession)
        return try Activity.decoder.decode(StravaTokenResponse.self, from: data).session()
    }

    /// Tells Strava to forget this app's access. Best effort: signing out locally goes ahead anyway.
    func deauthorize() async {
        _ = try? await Self.postForm(URL(string: "https://www.strava.com/oauth/deauthorize")!,
                                     ["access_token": session.accessToken], urlSession: urlSession)
    }

    // MARK: Activities

    /// One page of activities, newest first, without splits (Strava's list leaves them out).
    /// `page` starts at 1.
    func activities(page: Int, perPage: Int) async throws -> [Activity] {
        try await get("athlete/activities", query: ["page": "\(page)", "per_page": "\(perPage)"])
    }

    /// One activity with its kilometer and mile splits.
    func activity(id: Int64) async throws -> Activity {
        try await get("activities/\(id)", query: ["include_all_efforts": "false"])
    }

    // MARK: Requests

    private func get<T: Decodable>(_ path: String, query: [String: String], isRetry: Bool = false) async throws -> T {
        if session.needsRefresh(at: .now) { try await refresh() }
        var components = URLComponents(url: Self.api.appending(path: path), resolvingAgainstBaseURL: false)!
        components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        var request = URLRequest(url: components.url!)
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await urlSession.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch status {
        case 200..<300:
            return try Activity.decoder.decode(T.self, from: data)
        case 401 where !isRetry:
            // The token was revoked or expired early: refresh once and try again.
            try await refresh()
            return try await get(path, query: query, isRetry: true)
        case 401: throw StravaError.signedOut
        case 429: throw StravaError.rateLimited
        default: throw StravaError.server(status)
        }
    }

    private func refresh() async throws {
        let data: Data
        do {
            data = try await Self.postForm(Self.tokenURL, [
                "client_id": config.clientID, "client_secret": config.clientSecret,
                "refresh_token": session.refreshToken, "grant_type": "refresh_token",
            ], urlSession: urlSession)
        } catch StravaError.server(let status) where (400..<500).contains(status) && status != 429 {
            throw StravaError.signedOut
        }
        session = try Activity.decoder.decode(StravaTokenResponse.self, from: data).session(keeping: session)
        session.save()
    }

    private static func postForm(_ url: URL, _ form: [String: String], urlSession: URLSession) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var body = URLComponents()
        body.queryItems = form.map { URLQueryItem(name: $0.key, value: $0.value) }
        request.httpBody = Data((body.percentEncodedQuery ?? "").utf8)
        let (data, response) = try await urlSession.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw status == 429 ? StravaError.rateLimited : StravaError.server(status)
        }
        return data
    }
}
