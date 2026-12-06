import SwiftUI

/// Draws a route (points normalized by `Polyline.normalizedPoints`) centered in its frame,
/// keeping the route's proportions.
struct RouteShape: Shape {
    let points: [CGPoint]
    let aspect: CGFloat

    init(_ coordinates: [Coordinate]) {
        (points, aspect) = Polyline.normalizedPoints(coordinates)
    }

    func path(in rect: CGRect) -> Path {
        guard points.count > 1 else { return Path() }
        let place = placement(in: rect)
        var path = Path()
        path.addLines(points.map(place))
        return path
    }

    /// The route's starting point inside `rect`, for the start marker.
    func start(in rect: CGRect) -> CGPoint? {
        guard points.count > 1, let first = points.first else { return nil }
        return placement(in: rect)(first)
    }

    /// Maps a normalized point into `rect`: the route's bounding box is scaled to fit
    /// and centered.
    private func placement(in rect: CGRect) -> (CGPoint) -> CGPoint {
        let unit = aspect >= 1 ? CGSize(width: 1, height: 1 / aspect) : CGSize(width: aspect, height: 1)
        let scale = min(rect.width / unit.width, rect.height / unit.height)
        let origin = CGPoint(x: rect.midX - unit.width * scale / 2, y: rect.midY - unit.height * scale / 2)
        return { CGPoint(x: origin.x + $0.x * scale, y: origin.y + $0.y * scale) }
    }
}

/// A route line with a start marker.
struct RouteView: View {
    let coordinates: [Coordinate]
    var color: Color = Theme.accent
    var lineWidth: CGFloat = 4
    var showsStart = true
    /// Inside of the start marker.
    var startFill: Color = Theme.ground

    var body: some View {
        let shape = RouteShape(coordinates)
        GeometryReader { proxy in
            let rect = CGRect(origin: .zero, size: proxy.size).insetBy(dx: lineWidth, dy: lineWidth)
            ZStack {
                shape.path(in: rect)
                    .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
                if showsStart, let start = shape.start(in: rect) {
                    Circle()
                        .fill(startFill)
                        .overlay(Circle().stroke(color, lineWidth: lineWidth * 0.7))
                        .frame(width: lineWidth * 2.6, height: lineWidth * 2.6)
                        .position(start)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Bars for per-km or per-mile splits: taller means faster; the fastest split uses the accent.
struct SplitBars: View {
    let splits: [Activity.Split]
    var barColor: Color = Theme.mutedBar
    var accent: Color = Theme.accent
    var spacing: CGFloat = 5
    var minFraction: CGFloat = 0.2

    var body: some View {
        // Ranking by pace is the same in any unit.
        let paces = splits.compactMap { $0.pace(.kilometers) }
        let fastest = paces.min() ?? 0, slowest = paces.max() ?? 0
        GeometryReader { proxy in
            HStack(alignment: .bottom, spacing: spacing) {
                ForEach(splits, id: \.split) { split in
                    let pace = split.pace(.kilometers) ?? slowest
                    let speedFraction = slowest > fastest ? (slowest - pace) / (slowest - fastest) : 1
                    RoundedRectangle(cornerRadius: 3)
                        .fill(pace == fastest ? accent : barColor)
                        .frame(height: proxy.size.height * (minFraction + (1 - minFraction) * speedFraction))
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .accessibilityHidden(true)
    }
}
