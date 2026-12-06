import Foundation

/// One activity, shaped like the subset of Strava's `DetailedActivity` the app uses.
/// Decode with `Activity.decoder` (snake_case keys, ISO 8601 dates).
struct Activity: Identifiable, Codable, Hashable {
    let id: Int64
    let name: String
    let sportType: String
    /// Strava's `start_date_local`: the wall-clock time where the activity happened,
    /// encoded with a `Z` suffix. Always format it in UTC to show that wall-clock time.
    let startDateLocal: Date
    /// Meters.
    let distance: Double
    /// Seconds.
    let movingTime: Int
    /// Seconds.
    let elapsedTime: Int
    /// Meters.
    let totalElevationGain: Double
    let averageHeartrate: Double?
    let maxHeartrate: Double?
    /// Strava reports running cadence for one leg; double it for steps per minute.
    let averageCadence: Double?
    let map: ActivityMap
    /// One split per kilometer.
    let splitsMetric: [Split]?
    /// One split per mile.
    let splitsStandard: [Split]?

    struct ActivityMap: Codable, Hashable {
        let summaryPolyline: String?
    }

    struct Split: Codable, Hashable {
        /// Meters.
        let distance: Double
        let elapsedTime: Int
        let movingTime: Int
        /// Meters per second.
        let averageSpeed: Double
        /// 1-based index.
        let split: Int
        let elevationDifference: Double?
        let averageHeartrate: Double?

        /// Seconds per kilometer or mile, or nil for a zero-length split.
        func pace(_ unit: DistanceUnit) -> Double? {
            distance > 0 ? Double(movingTime) / (distance / unit.meters) : nil
        }
    }

    static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    /// The match for `decoder`, for saving activities on the phone.
    static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}

extension Activity {
    enum Kind: String, CaseIterable, Identifiable {
        case run = "Run", ride = "Ride", walk = "Walk", other = "Other"
        var id: String { rawValue }

        /// SF Symbol for the sport, where there's no route to draw.
        var symbol: String {
            switch self {
            case .run: "figure.run"
            case .ride: "figure.outdoor.cycle"
            case .walk: "figure.walk"
            case .other: "figure.mixed.cardio"
            }
        }
    }

    var kind: Kind {
        switch sportType {
        case "Run", "TrailRun", "VirtualRun": .run
        case "Ride", "GravelRide", "MountainBikeRide", "EBikeRide", "VirtualRide": .ride
        case "Walk", "Hike": .walk
        default: .other
        }
    }

    /// Average pace in seconds per kilometer or mile, or nil when there is no distance.
    func averagePace(_ unit: DistanceUnit) -> Double? {
        distance > 0 ? Double(movingTime) / (distance / unit.meters) : nil
    }

    /// Steps per minute for runs and walks (Strava stores one leg's cadence).
    var stepsPerMinute: Int? {
        guard let averageCadence, kind == .run || kind == .walk else { return nil }
        return Int((averageCadence * 2).rounded())
    }

    /// Splits in `unit` long enough to compare: drops a short remainder (under half a unit)
    /// at the end of a run.
    func fullSplits(_ unit: DistanceUnit) -> [Split] {
        let splits = unit == .kilometers ? splitsMetric : splitsStandard
        return (splits ?? []).filter { $0.distance >= unit.meters / 2 }
    }

    /// The fastest of `fullSplits(unit)`.
    func fastestSplit(_ unit: DistanceUnit) -> Split? {
        fullSplits(unit).min { ($0.pace(unit) ?? .infinity) < ($1.pace(unit) ?? .infinity) }
    }

    var route: [Coordinate] {
        guard let line = map.summaryPolyline, !line.isEmpty else { return [] }
        return Polyline.decode(line)
    }
}
