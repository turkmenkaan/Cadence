import Foundation

/// The person's distance unit, stored in settings. Elevation follows it (meters or feet).
enum DistanceUnit: String, CaseIterable, Identifiable {
    case kilometers, miles

    static let storageKey = "distanceUnit"

    /// Miles where the region uses US customary units, kilometers everywhere else.
    static var regionDefault: DistanceUnit {
        Locale.current.measurementSystem == .us ? .miles : .kilometers
    }

    var id: String { rawValue }
    var title: String { self == .kilometers ? "Kilometers" : "Miles" }

    /// Meters in one unit.
    var meters: Double { self == .kilometers ? 1000 : 1609.344 }
    /// "km" / "mi", after a distance or a pace.
    var symbol: String { self == .kilometers ? "km" : "mi" }
    /// How one split is named: "km 3", "mile 3".
    var splitName: String { self == .kilometers ? "km" : "mile" }
    /// "m" / "ft".
    var elevationSymbol: String { self == .kilometers ? "m" : "ft" }
}
