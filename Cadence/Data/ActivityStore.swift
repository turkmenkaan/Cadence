import Foundation
import Observation

/// Where the sample runs come from (Strava activities come from `StravaClient`, page by page).
protocol ActivityProvider {
    func recentActivities() async throws -> [Activity]
}

struct SampleActivityProvider: ActivityProvider {
    var now: Date = .now
    var calendar: Calendar = .current

    func recentActivities() async throws -> [Activity] {
        guard let url = Bundle.main.url(forResource: "SampleActivities", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let activities = try Activity.decoder.decode([Activity].self, from: Data(contentsOf: url))
        return Self.shiftedToToday(activities, now: now, calendar: calendar)
    }

    /// Moves every sample date by the same number of days so the newest one is today,
    /// keeping times of day, so the feed always reads "Today", "Wed" and so on.
    static func shiftedToToday(_ activities: [Activity], now: Date, calendar: Calendar) -> [Activity] {
        guard let newest = activities.map(\.startDateLocal).max() else { return activities }
        let utc = Format.utcCalendar
        let newestDay = utc.startOfDay(for: newest)
        guard let today = utc.date(from: calendar.dateComponents([.year, .month, .day], from: now)),
              let offset = utc.dateComponents([.day], from: newestDay, to: today).day else { return activities }
        return activities
            .map { $0.withStart(utc.date(byAdding: .day, value: offset, to: $0.startDateLocal) ?? $0.startDateLocal) }
            .sorted { $0.startDateLocal > $1.startDateLocal }
    }
}

private extension Activity {
    func withStart(_ date: Date) -> Activity {
        Activity(id: id, name: name, sportType: sportType, startDateLocal: date, distance: distance,
                 movingTime: movingTime, elapsedTime: elapsedTime, totalElevationGain: totalElevationGain,
                 averageHeartrate: averageHeartrate, maxHeartrate: maxHeartrate, averageCadence: averageCadence,
                 map: map, splitsMetric: splitsMetric, splitsStandard: splitsStandard)
    }
}

/// The activities the app shows: the athlete's from Strava once they connect, the bundled
/// samples before that (for the welcome screen and "Try it with a sample run").
@MainActor
@Observable
final class ActivityStore {
    enum State {
        case loading
        case loaded([Activity])
        case failed(String)
    }

    private(set) var state: State = .loading
    private(set) var lastSynced: Date?
    /// Why the last sync failed, while older activities are still on screen.
    private(set) var syncError: String?
    /// Shown on the welcome screen after Strava signs the person out.
    private(set) var notice: String?
    private(set) var athleteName: String?
    private(set) var isConnected = false
    var isSampleData: Bool { !isConnected }

    /// Activities per page of the list.
    static let pageSize = 10
    /// The page on screen, from 1 (newest).
    private(set) var page = 1
    private(set) var isLoadingPage = false
    /// Why the last page switch failed, shown above the page buttons.
    private(set) var pageError: String?
    /// Pages fetched since the last refresh, by number.
    private var pages: [Int: [Activity]] = [:]
    /// Known once Strava returns a short page. Strava doesn't give a total count.
    private var lastPage: Int?
    /// Bumped whenever the list restarts from page 1, so a page request that was already
    /// running when that happened is dropped instead of shown over the fresh list.
    private var listGeneration = 0

    /// Pages to offer: up to the last one if known, else one past the furthest fetched.
    var pageCount: Int { lastPage ?? ((pages.keys.max() ?? 1) + 1) }

    private var client: StravaClient?
    /// Activities fetched with their splits, by id.
    private var details: [Int64: Activity] = [:]
    private let sample: ActivityProvider
    private let cache: ActivityCache

    init(sample: ActivityProvider = SampleActivityProvider(), cache: ActivityCache = .standard,
         config: StravaConfig? = .current, session: StravaSession? = StravaSession.load()) {
        self.sample = sample
        self.cache = cache
        if let config, let session {
            client = StravaClient(config: config, session: session)
            athleteName = session.athleteName
            isConnected = true
            if let saved = cache.loadList() {
                let first = Array(saved.prefix(Self.pageSize))
                remember(first, as: 1)
                state = .loaded(first)
            }
            details = Dictionary(cache.loadDetails().map { ($0.id, $0) }) { first, _ in first }
        }
    }

    var activities: [Activity] {
        if case .loaded(let list) = state { return list }
        return []
    }

    /// Signs in with Strava. `authenticate` shows Strava's page and returns the address Strava
    /// sends the person back to.
    func connect(authenticate: (URL, String) async throws -> URL) async throws {
        guard let config = StravaConfig.current else { throw StravaError.notConfigured }
        let callback = try await authenticate(config.authorizeURL, StravaConfig.callbackScheme)
        let code = try StravaClient.authorizationCode(from: callback)
        let session = try await StravaClient.exchange(code: code, config: config)
        session.save()
        client = StravaClient(config: config, session: session)
        athleteName = session.athleteName
        details = [:]
        notice = nil
        syncError = nil
        state = .loading
        isConnected = true
        await refresh()
    }

    /// Signs out of Strava and deletes everything saved from it, back to the sample runs.
    func disconnect() async {
        await client?.deauthorize()
        await signOut(notice: nil)
    }

    func refresh() async {
        guard let client else {
            do { state = .loaded(try await sample.recentActivities()) } catch {
                state = .failed("Couldn't load the sample runs.")
            }
            return
        }
        do {
            listGeneration += 1
            let list = try await client.activities(page: 1, perPage: Self.pageSize)
            cache.saveList(list)
            pages = [:]
            lastPage = nil
            remember(list, as: 1)
            page = 1
            pageError = nil
            state = .loaded(list)
            lastSynced = .now
            syncError = nil
        } catch StravaError.signedOut {
            await signOut(notice: StravaError.signedOut.errorDescription)
        } catch {
            let message = Self.message(for: error)
            if case .loaded = state { syncError = message } else { state = .failed(message) }
        }
    }

    /// Shows page `number` (from 1), fetching it from Strava the first time.
    func showPage(_ number: Int) async {
        guard let client, number >= 1, number <= pageCount, !isLoadingPage else { return }
        if let saved = pages[number] {
            page = number
            pageError = nil
            state = .loaded(saved)
            return
        }
        isLoadingPage = true
        defer { isLoadingPage = false }
        let generation = listGeneration
        do {
            // Not tied to the calling view, so leaving the screen mustn't cancel the request.
            let list = try await Task { try await client.activities(page: number, perPage: Self.pageSize) }.value
            guard generation == listGeneration else { return }
            pageError = nil
            if list.isEmpty && number > 1 {
                // The previous page was exactly full and the last one.
                lastPage = number - 1
                return
            }
            remember(list, as: number)
            page = number
            state = .loaded(list)
        } catch StravaError.signedOut {
            await signOut(notice: StravaError.signedOut.errorDescription)
        } catch {
            if generation == listGeneration { pageError = Self.message(for: error) }
        }
    }

    private func remember(_ list: [Activity], as number: Int) {
        pages[number] = list
        if list.count < Self.pageSize {
            lastPage = number
        } else if let last = lastPage, last <= number {
            lastPage = nil
        }
    }

    /// Page numbers for the buttons, with nil where a run of pages is left out:
    /// 1 … 4 5 6 … 12. Shows every page when there are seven or fewer.
    nonisolated static func pageButtons(current: Int, count: Int) -> [Int?] {
        guard count > 7 else { return Array(1...max(count, 1)) }
        let shown = Set([1, count, current - 1, current, current + 1]).filter { (1...count).contains($0) }.sorted()
        var buttons: [Int?] = []
        for number in shown {
            if let previous = buttons.last ?? nil, number - previous > 1 { buttons.append(nil) }
            buttons.append(number)
        }
        return buttons
    }

    /// The activity with its splits. Strava's list leaves splits out, so each activity is
    /// fetched in full the first time it's opened and kept after that. Falls back to the
    /// activity as given if Strava can't be reached.
    func detailed(_ activity: Activity) async -> Activity {
        if let saved = details[activity.id] { return saved }
        guard let client, activity.splitsMetric == nil else { return activity }
        do {
            let full = try await client.activity(id: activity.id)
            details[full.id] = full
            cache.saveDetails(Array(details.values))
            return full
        } catch StravaError.signedOut {
            await signOut(notice: StravaError.signedOut.errorDescription)
        } catch {}
        return activity
    }

    private func signOut(notice: String?) async {
        StravaSession.remove()
        cache.clear()
        client = nil
        isConnected = false
        athleteName = nil
        details = [:]
        lastSynced = nil
        syncError = nil
        pages = [:]
        lastPage = nil
        page = 1
        pageError = nil
        listGeneration += 1
        self.notice = notice
        await refresh()
    }

    static func message(for error: Error) -> String {
        if let error = error as? StravaError { return error.errorDescription ?? "Something went wrong." }
        if error is URLError { return "You're offline. Pull down to try again." }
        return "Couldn't load your activities. Pull down to try again."
    }
}
