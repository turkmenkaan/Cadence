import SwiftUI

/// Places a series of values across a rect: first value at the left edge, last at the right,
/// lowest at the bottom, highest at the top.
private func chartPoints(_ values: [Double], in rect: CGRect) -> [CGPoint] {
    guard values.count > 1, let lo = values.min(), let hi = values.max() else { return [] }
    let range = hi - lo
    return values.enumerated().map { index, value in
        let fraction = range > 0 ? (value - lo) / range : 0.5
        return CGPoint(x: rect.minX + rect.width * CGFloat(index) / CGFloat(values.count - 1),
                       y: rect.maxY - rect.height * CGFloat(fraction))
    }
}

/// Smooth curve through the points (horizontal tangents at each point, so it never overshoots).
private func smoothCurve(through points: [CGPoint], into path: inout Path) {
    for (previous, point) in zip(points, points.dropFirst()) {
        let midX = (previous.x + point.x) / 2
        path.addCurve(to: point, control1: CGPoint(x: midX, y: previous.y), control2: CGPoint(x: midX, y: point.y))
    }
}

/// A smooth line through a series, scaled to the frame.
struct ChartLine: Shape {
    let values: [Double]

    func path(in rect: CGRect) -> Path {
        let points = chartPoints(values, in: rect)
        guard let first = points.first else { return Path() }
        var path = Path()
        path.move(to: first)
        smoothCurve(through: points, into: &path)
        return path
    }
}

/// The area under `ChartLine`, closed along the bottom edge.
struct ChartArea: Shape {
    let values: [Double]

    func path(in rect: CGRect) -> Path {
        let points = chartPoints(values, in: rect)
        guard let first = points.first, let last = points.last else { return Path() }
        var path = Path()
        path.move(to: CGPoint(x: first.x, y: rect.maxY))
        path.addLine(to: first)
        smoothCurve(through: points, into: &path)
        path.addLine(to: CGPoint(x: last.x, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

extension Activity {
    /// Height above the start at each split boundary, in meters: 0 at the start, then the
    /// running sum of each split's elevation change.
    func elevationProfile(_ unit: DistanceUnit) -> [Double] {
        let splits = (unit == .kilometers ? splitsMetric : splitsStandard) ?? []
        return splits.reduce(into: [0]) { profile, split in
            profile.append(profile.last! + (split.elevationDifference ?? 0))
        }
    }

    /// Average heart rate of each split, where the activity recorded it.
    func splitHeartRates(_ unit: DistanceUnit) -> [Double] {
        ((unit == .kilometers ? splitsMetric : splitsStandard) ?? []).compactMap(\.averageHeartrate)
    }
}

/// A running track seen from above: a stadium shape (two straights joined by half circles).
struct TrackOval: Shape {
    func path(in rect: CGRect) -> Path {
        Path(roundedRect: rect, cornerRadius: rect.height / 2)
    }
}
