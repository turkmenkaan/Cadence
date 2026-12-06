import Foundation
import Testing
@testable import Cadence

struct StravaAuthTests {
    @Test func readsTheCodeWhenActivitiesAreAllowed() throws {
        let url = URL(string: "cadence://localhost?state=&code=abc123&scope=read,activity:read_all")!
        #expect(try StravaClient.authorizationCode(from: url) == "abc123")
    }

    @Test func refusesWhenThePersonCancelsOrUnticksActivities() {
        #expect(throws: StravaError.denied) {
            try StravaClient.authorizationCode(from: URL(string: "cadence://localhost?state=&error=access_denied")!)
        }
        #expect(throws: StravaError.missingScope) {
            try StravaClient.authorizationCode(from: URL(string: "cadence://localhost?code=abc&scope=read")!)
        }
    }

    @Test func configNeedsRealKeys() {
        #expect(StravaConfig.from(info: [:]) == nil)
        #expect(StravaConfig.from(info: ["StravaClientID": "304273", "StravaClientSecret": "PASTE_CLIENT_SECRET_HERE"]) == nil)
        #expect(StravaConfig.from(info: ["StravaClientID": "", "StravaClientSecret": "x"]) == nil)
        let config = StravaConfig.from(info: ["StravaClientID": "304273", "StravaClientSecret": "s3cret"])
        let query = config.flatMap { URLComponents(url: $0.authorizeURL, resolvingAgainstBaseURL: false)?.queryItems } ?? []
        #expect(query.contains(URLQueryItem(name: "client_id", value: "304273")))
        #expect(query.contains(URLQueryItem(name: "redirect_uri", value: "cadence://localhost")))
    }

    @Test func tokenResponseBecomesASessionAndRefreshKeepsTheName() throws {
        let first = Data("""
        {"token_type":"Bearer","expires_at":1765000000,"expires_in":21600,"refresh_token":"r1",
         "access_token":"a1","athlete":{"id":1,"firstname":"Sam","lastname":"Lee"}}
        """.utf8)
        let session = try Activity.decoder.decode(StravaTokenResponse.self, from: first).session()
        #expect(session == StravaSession(accessToken: "a1", refreshToken: "r1", expiresAt: 1765000000, athleteName: "Sam Lee"))

        let refresh = Data(#"{"access_token":"a2","refresh_token":"r2","expires_at":1765021600,"expires_in":21600}"#.utf8)
        let renewed = try Activity.decoder.decode(StravaTokenResponse.self, from: refresh).session(keeping: session)
        #expect(renewed.accessToken == "a2" && renewed.athleteName == "Sam Lee")
    }

    @Test func refreshesFiveMinutesBeforeExpiry() {
        let session = StravaSession(accessToken: "a", refreshToken: "r", expiresAt: 10_000, athleteName: nil)
        #expect(!session.needsRefresh(at: Date(timeIntervalSince1970: 9_000)))
        #expect(session.needsRefresh(at: Date(timeIntervalSince1970: 9_800)))
    }
}

struct StravaActivityTests {
    /// Trimmed from a real `GET /athlete/activities` item: extra fields, no splits.
    static let summary = Data("""
    [{"resource_state":2,"athlete":{"id":1,"resource_state":1},"name":"Lunch Run","distance":5012.3,
      "moving_time":1620,"elapsed_time":1700,"total_elevation_gain":31.0,"type":"Run","sport_type":"Run",
      "id":16123456789,"start_date":"2026-12-05T11:02:00Z","start_date_local":"2026-12-05T12:02:00Z",
      "timezone":"(GMT+01:00) Europe/Berlin","map":{"id":"a161","summary_polyline":"_p~iF~ps|U_ulLnnqC","resource_state":2},
      "average_speed":3.094,"has_heartrate":true,"average_heartrate":151.2,"max_heartrate":172.0,"average_cadence":84.5},
     {"name":"Treadmill","distance":3000,"moving_time":1000,"elapsed_time":1000,"total_elevation_gain":0,
      "sport_type":"VirtualRun","id":2,"start_date_local":"2026-12-04T07:00:00Z","map":{"summary_polyline":""}}]
    """.utf8)

    @Test func decodesStravasActivityList() throws {
        let activities = try Activity.decoder.decode([Activity].self, from: Self.summary)
        #expect(activities.count == 2)
        #expect(activities[0].id == 16123456789 && activities[0].kind == .run && activities[0].splitsMetric == nil)
        #expect(activities[0].route.count == 2)
        #expect(activities[1].averageHeartrate == nil && activities[1].route.isEmpty)
    }

    @Test func cacheRoundTripsAndClears() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let cache = ActivityCache(directory: directory)
        let activities = try Activity.decoder.decode([Activity].self, from: Self.summary)
        cache.saveList(activities)
        #expect(cache.loadList() == activities)
        cache.clear()
        #expect(cache.loadList() == nil)
    }
}

struct PagingTests {
    @Test func pageButtonsShowEveryPageWhenFew() {
        #expect(ActivityStore.pageButtons(current: 1, count: 1) == [1])
        #expect(ActivityStore.pageButtons(current: 2, count: 3) == [1, 2, 3])
        #expect(ActivityStore.pageButtons(current: 4, count: 7) == [1, 2, 3, 4, 5, 6, 7])
    }

    @Test func pageButtonsLeaveOutRunsOfPages() {
        #expect(ActivityStore.pageButtons(current: 1, count: 12) == [1, 2, nil, 12])
        #expect(ActivityStore.pageButtons(current: 6, count: 12) == [1, nil, 5, 6, 7, nil, 12])
        #expect(ActivityStore.pageButtons(current: 3, count: 12) == [1, 2, 3, 4, nil, 12])
        #expect(ActivityStore.pageButtons(current: 12, count: 12) == [1, nil, 11, 12])
    }
}
