import Foundation

/// The person's Strava sign-in, kept in the keychain.
struct StravaSession: Codable, Equatable, Sendable {
    var accessToken: String
    var refreshToken: String
    /// Seconds since 1970 when `accessToken` stops working (Strava gives six hours).
    var expiresAt: Int
    var athleteName: String?

    private static let keychainAccount = "strava.session"

    static func load() -> StravaSession? {
        Keychain.data(for: keychainAccount).flatMap { try? JSONDecoder().decode(StravaSession.self, from: $0) }
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { Keychain.set(data, for: Self.keychainAccount) }
    }

    static func remove() {
        Keychain.remove(keychainAccount)
    }

    /// True within five minutes of expiry, so a request never starts with a token about to lapse.
    func needsRefresh(at date: Date) -> Bool {
        Double(expiresAt) - date.timeIntervalSince1970 < 300
    }
}

/// Strava's reply when a code or refresh token is exchanged for an access token.
struct StravaTokenResponse: Decodable {
    let accessToken: String
    let refreshToken: String
    let expiresAt: Int
    /// Only in the first exchange, not in refreshes.
    let athlete: Athlete?

    struct Athlete: Decodable {
        let firstname: String?
        let lastname: String?
    }

    /// Keeps the athlete's name from `previous` when Strava leaves it out (refreshes).
    func session(keeping previous: StravaSession? = nil) -> StravaSession {
        let name = [athlete?.firstname, athlete?.lastname].compactMap { $0 }.joined(separator: " ")
        return StravaSession(accessToken: accessToken, refreshToken: refreshToken, expiresAt: expiresAt,
                             athleteName: name.isEmpty ? previous?.athleteName : name)
    }
}
