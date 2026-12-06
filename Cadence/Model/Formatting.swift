import Foundation

/// Text for distances, times and paces.
enum Format {
    /// 10020 m -> "10.02" km or "6.23" mi
    static func distance(_ meters: Double, _ unit: DistanceUnit) -> String {
        String(format: "%.2f", meters / unit.meters)
    }

    /// 3161 s -> "52:41", 6728 s -> "1:52:08"
    static func duration(_ seconds: Int) -> String {
        let h = seconds / 3600, m = (seconds % 3600) / 60, s = seconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    /// 315.4 s per km (or mile) -> "5:15"
    static func pace(_ secondsPerUnit: Double) -> String {
        let total = Int(secondsPerUnit.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    /// 86.4 m -> "86" (kilometers) or "283" feet (miles); pair with `unit.elevationSymbol`.
    static func elevationValue(_ meters: Double, _ unit: DistanceUnit) -> String {
        let value = unit == .kilometers ? meters : meters / 0.3048
        return "\(Int(value.rounded()))"
    }

    /// 86.4 m -> "86 m" or "283 ft"
    static func elevation(_ meters: Double, _ unit: DistanceUnit) -> String {
        "\(elevationValue(meters, unit)) \(unit.elevationSymbol)"
    }

    /// "Today · 7:12 AM", "Yesterday · …", "Wed · …" within a week, else "Nov 26 · …".
    /// `local` is a Strava `start_date_local`, so it is read in UTC; `now` is the device's time.
    static func when(_ local: Date, now: Date = .now, calendar deviceCalendar: Calendar = .current) -> String {
        "\(day(local, now: now, calendar: deviceCalendar)) · \(time(local))"
    }

    static func day(_ local: Date, now: Date = .now, calendar deviceCalendar: Calendar = .current) -> String {
        let activityDay = utcCalendar.dateComponents([.year, .month, .day], from: local)
        let today = deviceCalendar.dateComponents([.year, .month, .day], from: now)
        guard let a = utcCalendar.date(from: activityDay), let t = utcCalendar.date(from: today) else { return "" }
        let days = utcCalendar.dateComponents([.day], from: a, to: t).day ?? 0
        switch days {
        case 0: return "Today"
        case 1: return "Yesterday"
        case 2...6: return weekdayFormatter.string(from: local)
        default: return monthDayFormatter.string(from: local)
        }
    }

    /// "Dec 5": a date that still reads right after the day has passed.
    static func shortDate(_ local: Date) -> String {
        monthDayFormatter.string(from: local)
    }

    static func time(_ local: Date) -> String {
        timeFormatter.string(from: local)
    }

    static let utcCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private static func utcFormatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = format
        return formatter
    }

    private static let weekdayFormatter = utcFormatter("EEE")
    private static let monthDayFormatter = utcFormatter("MMM d")
    private static let timeFormatter = utcFormatter("h:mm a")
}
