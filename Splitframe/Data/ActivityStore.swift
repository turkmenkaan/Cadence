import Foundation
import Observation

/// Where activities come from. Sample data for now; the Strava client will be the second
/// implementation, so views never need to know which one they are using.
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
    let isSampleData: Bool
    private let provider: ActivityProvider

    init(provider: ActivityProvider = SampleActivityProvider(), isSampleData: Bool = true) {
        self.provider = provider
        self.isSampleData = isSampleData
    }

    var activities: [Activity] {
        if case .loaded(let list) = state { return list }
        return []
    }

    func refresh() async {
        do {
            state = .loaded(try await provider.recentActivities())
            lastSynced = .now
        } catch {
            state = .failed("Couldn't load your activities. Pull down to try again.")
        }
    }
}
