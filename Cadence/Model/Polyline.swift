import CoreGraphics
import Foundation

struct Coordinate: Hashable {
    let latitude: Double
    let longitude: Double
}

/// Google's encoded polyline format, which Strava uses for `summary_polyline`.
enum Polyline {
    static func decode(_ encoded: String, precision: Double = 1e5) -> [Coordinate] {
        let bytes = Array(encoded.utf8)
        var index = 0
        var lat = 0
        var lng = 0
        var result: [Coordinate] = []

        func nextValue() -> Int? {
            var shift = 0
            var value = 0
            while index < bytes.count {
                let byte = Int(bytes[index]) - 63
                index += 1
                value |= (byte & 0x1F) << shift
                shift += 5
                if byte < 0x20 {
                    return (value & 1) != 0 ? ~(value >> 1) : (value >> 1)
                }
            }
            return nil
        }

        while index < bytes.count {
            guard let dLat = nextValue(), let dLng = nextValue() else { break }
            lat += dLat
            lng += dLng
            result.append(Coordinate(latitude: Double(lat) / precision, longitude: Double(lng) / precision))
        }
        return result
    }

    /// Projects coordinates to a flat shape and scales it into a unit box, keeping the
    /// route's proportions. Points run 0...1 on the longer side; y grows downward.
    static func normalizedPoints(_ coordinates: [Coordinate]) -> (points: [CGPoint], aspect: CGFloat) {
        guard coordinates.count > 1 else { return ([], 1) }
        let meanLat = coordinates.map(\.latitude).reduce(0, +) / Double(coordinates.count)
        let xScale = cos(meanLat * .pi / 180)
        let raw = coordinates.map { CGPoint(x: $0.longitude * xScale, y: -$0.latitude) }
        let minX = raw.map(\.x).min()!, maxX = raw.map(\.x).max()!
        let minY = raw.map(\.y).min()!, maxY = raw.map(\.y).max()!
        let width = max(maxX - minX, 1e-9), height = max(maxY - minY, 1e-9)
        let side = max(width, height)
        let points = raw.map { CGPoint(x: ($0.x - minX) / side, y: ($0.y - minY) / side) }
        return (points, width / height)
    }
}
