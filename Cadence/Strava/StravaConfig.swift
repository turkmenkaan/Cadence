import Foundation

/// The app's Strava API keys. They are written into Info.plist at build time from
/// Secrets.xcconfig, so they never sit in the source code.
struct StravaConfig: Sendable {
    let clientID: String
    let clientSecret: String

    /// Strava sends the person back to this address after they approve. Its host must match
    /// the "Authorization Callback Domain" in Strava's API settings.
    static let callbackScheme = "cadence"
    static let redirectURI = "cadence://localhost"
    /// Profile basics plus every activity, including ones only the athlete can see.
    static let scope = "read,activity:read_all"

    /// The keys from Info.plist, or nil when Secrets.xcconfig is missing or still has placeholders.
    static var current: StravaConfig? {
        from(info: Bundle.main.infoDictionary ?? [:])
    }

    static func from(info: [String: Any]) -> StravaConfig? {
        guard let id = info["StravaClientID"] as? String, Int(id) != nil,
              let secret = info["StravaClientSecret"] as? String,
              !secret.isEmpty, !secret.hasPrefix("PASTE_") else { return nil }
        return StravaConfig(clientID: id, clientSecret: secret)
    }

    /// Strava's sign-in and approval page.
    var authorizeURL: URL {
        var components = URLComponents(string: "https://www.strava.com/oauth/mobile/authorize")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: Self.redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "approval_prompt", value: "auto"),
            URLQueryItem(name: "scope", value: Self.scope),
        ]
        return components.url!
    }
}

enum StravaError: LocalizedError, Equatable {
    /// Secrets.xcconfig is missing or incomplete.
    case notConfigured
    /// The person tapped Cancel on Strava's page.
    case denied
    /// The person unticked "View data about your activities".
    case missingScope
    /// Strava no longer accepts the saved session (revoked in Strava's settings, for example).
    case signedOut
    case rateLimited
    case server(Int)

    var errorDescription: String? {
        switch self {
        case .notConfigured: "Strava keys are missing. Add them to Secrets.xcconfig and build again."
        case .denied: "Strava access wasn't allowed."
        case .missingScope: "Cadence needs permission to view your activities. Connect again and leave that box ticked."
        case .signedOut: "Strava signed you out. Connect again to keep syncing."
        case .rateLimited: "Strava is limiting requests right now. Try again in 15 minutes."
        case .server(let status): "Strava couldn't be reached (error \(status)). Try again shortly."
        }
    }
}
