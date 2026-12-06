import SwiftUI
import UIKit

enum GraphicTemplate: String, CaseIterable, Identifiable, Codable {
    case classic = "Classic", headline = "Headline", card = "Card", route = "Route", stack = "Stack"
    case stamp = "Stamp", track = "Track", splits = "Splits", climb = "Climb", heart = "Heart", minimal = "Minimal"
    var id: String { rawValue }

    /// The templates that have something to show for `activity`: the chart templates
    /// need splits, and Heart needs heart rate.
    static func available(for activity: Activity) -> [GraphicTemplate] {
        allCases.filter { template in
            switch template {
            case .splits, .climb: activity.fullSplits(.kilometers).count > 1
            case .heart: activity.averageHeartrate != nil
            case .route: !activity.route.isEmpty
            default: true
            }
        }
    }
}

/// The shape of the exported image. Every size is 360 points wide and exports at 3×.
enum GraphicSize: String, CaseIterable, Identifiable, Codable {
    case story = "Story", post = "Post", square = "Square"

    var id: String { rawValue }

    /// "9:16", "4:5", "1:1"
    var ratio: String {
        switch self {
        case .story: "9:16"
        case .post: "4:5"
        case .square: "1:1"
        }
    }

    /// Layout size in points: 1080×1920, 1080×1350 or 1080×1080 pixels at 3×.
    var designSize: CGSize {
        switch self {
        case .story: CGSize(width: 360, height: 640)
        case .post: CGSize(width: 360, height: 450)
        case .square: CGSize(width: 360, height: 360)
        }
    }
}

/// The editor choices that carry over to the next graphic.
struct GraphicLook: Codable, Equatable {
    var template: GraphicTemplate = .classic
    var style: GraphicStyle = .slate
    var size: GraphicSize = .story
    var showTime = true
    var showPace = true
    var showElevation = true

    static let storageKey = "lastLook"

    /// The last saved look, or the defaults if there is none or it can't be read.
    static func load(from defaults: UserDefaults = .standard) -> GraphicLook {
        guard let data = defaults.data(forKey: storageKey),
              let look = try? JSONDecoder().decode(GraphicLook.self, from: data) else { return GraphicLook() }
        return look
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(try? JSONEncoder().encode(self), forKey: Self.storageKey)
    }
}

struct GraphicOptions {
    var template: GraphicTemplate = .classic
    var size: GraphicSize = .story
    var style: GraphicStyle = .slate
    var showTime = true
    var showPace = true
    var showElevation = true
    var unit: DistanceUnit = .kilometers
    var background: UIImage?
    /// Zoom on top of the photo's fill size, within `PhotoFraming.scaleRange`.
    var photoScale: CGFloat = 1
    /// Shift of the photo's center, in design points; keep it inside `PhotoFraming.clampedOffset`.
    var photoOffset: CGSize = .zero

    init(look: GraphicLook = GraphicLook()) {
        self.look = look
    }

    var look: GraphicLook {
        get { GraphicLook(template: template, style: style, size: size,
                          showTime: showTime, showPace: showPace, showElevation: showElevation) }
        set {
            template = newValue.template; style = newValue.style; size = newValue.size
            showTime = newValue.showTime; showPace = newValue.showPace; showElevation = newValue.showElevation
        }
    }
}

/// Math for placing the background photo: it always covers the whole graphic.
enum PhotoFraming {
    static let scaleRange: ClosedRange<CGFloat> = 1...4

    /// The size that fills `frame` while keeping the photo's aspect ratio.
    static func fillSize(_ image: CGSize, in frame: CGSize) -> CGSize {
        guard image.width > 0, image.height > 0 else { return frame }
        let factor = max(frame.width / image.width, frame.height / image.height)
        return CGSize(width: image.width * factor, height: image.height * factor)
    }

    /// `offset` limited so no edge of the photo moves inside the frame.
    static func clampedOffset(_ offset: CGSize, image: CGSize, scale: CGFloat, in frame: CGSize) -> CGSize {
        let fill = fillSize(image, in: frame)
        let maxX = max(0, (fill.width * scale - frame.width) / 2)
        let maxY = max(0, (fill.height * scale - frame.height) / 2)
        return CGSize(width: min(max(offset.width, -maxX), maxX), height: min(max(offset.height, -maxY), maxY))
    }
}

/// The shareable graphic. Laid out in a fixed point space (the size's `designSize`) and
/// rendered at 3×, so the preview and the export match exactly.
struct GraphicCanvas: View {
    let activity: Activity
    let options: GraphicOptions

    private var size: CGSize { options.size.designSize }

    /// Picks a layout value for the current size.
    private func pick<T>(_ story: T, _ post: T, _ square: T) -> T {
        switch options.size {
        case .story: story
        case .post: post
        case .square: square
        }
    }

    var body: some View {
        ZStack {
            backdrop
            if hasPhoto { scrim }
            overlay
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .foregroundStyle(ink)
    }

    // MARK: Colors

    private var style: GraphicStyle { options.style }
    private var unit: DistanceUnit { options.unit }
    private var hasPhoto: Bool { options.background != nil }
    /// White over photos; the style's own text color on its plain background.
    private var ink: Color { hasPhoto ? .white : style.ink }
    private var heartColor: Color {
        switch style {
        case .ember: style.accent
        case .clay: Color(hex: 0xFFB4A5)
        default: Theme.heart
        }
    }

    @ViewBuilder private var backdrop: some View {
        if let image = options.background {
            let fill = PhotoFraming.fillSize(image.size, in: size)
            Image(uiImage: image)
                .resizable()
                .frame(width: fill.width * options.photoScale, height: fill.height * options.photoScale)
                .offset(options.photoOffset)
                .frame(width: size.width, height: size.height)
                .clipped()
        } else {
            LinearGradient(colors: style.backdrop, startPoint: .top, endPoint: .bottom)
        }
    }

    /// Darkens the part of the photo under the text so white text stays readable.
    @ViewBuilder private var scrim: some View {
        switch options.template {
        case .headline:
            EmptyView()
        case .card:
            // Only the name chip over the photo needs help.
            LinearGradient(colors: [.black.opacity(0.35), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.25))
        case .track:
            Color.black.opacity(0.35)
        case .stamp:
            LinearGradient(stops: [.init(color: .black.opacity(0.3), location: 0), .init(color: .clear, location: 0.3),
                                   .init(color: .clear, location: 0.55), .init(color: .black.opacity(0.6), location: 1)],
                           startPoint: .top, endPoint: .bottom)
        case .stack:
            LinearGradient(colors: [.black.opacity(0.6), .clear], startPoint: .leading, endPoint: UnitPoint(x: 0.75, y: 0.5))
        case .route:
            LinearGradient(stops: [.init(color: .black.opacity(0.45), location: 0), .init(color: .clear, location: 0.35),
                                   .init(color: .clear, location: 0.6), .init(color: .black.opacity(0.55), location: 1)],
                           startPoint: .top, endPoint: .bottom)
        default:
            LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .center, endPoint: .bottom)
        }
    }

    @ViewBuilder private var overlay: some View {
        switch options.template {
        case .classic: classic
        case .headline: headline
        case .card: card
        case .stamp: stamp
        case .track: track
        case .route: routeLayout
        case .stack: stack
        case .splits: splitsLayout
        case .climb: climb
        case .heart: heart
        case .minimal: minimal
        }
    }

    // MARK: Pieces

    private struct Stat: Identifiable {
        let value: String, label: String
        var id: String { label }
    }

    private var stats: [Stat] {
        var list: [Stat] = []
        if options.showTime { list.append(Stat(value: Format.duration(activity.movingTime), label: "time")) }
        if options.showPace, let pace = activity.averagePace(unit) { list.append(Stat(value: "\(Format.pace(pace)) /\(unit.symbol)", label: "pace")) }
        if options.showElevation { list.append(Stat(value: Format.elevation(activity.totalElevationGain, unit), label: "elev")) }
        return list
    }

    private func distance(_ size: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(Format.distance(activity.distance, unit)).font(Theme.display(size))
            Text(unit.symbol).font(Theme.display(size * 0.36))
        }
        .tracking(-size * 0.02)
        .shadow(color: .black.opacity(hasPhoto ? 0.25 : 0), radius: 6, y: 2)
    }

    private func statItem(_ stat: Stat) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(stat.value).font(.system(size: 19, weight: .semibold)).monospacedDigit()
            Text(stat.label).font(.system(size: 13, weight: .medium)).opacity(0.8)
        }
    }

    private func statRow(_ list: [Stat]? = nil) -> some View {
        HStack(alignment: .top, spacing: 22) {
            ForEach(list ?? stats) { statItem($0) }
        }
    }

    /// Stats as small labels over Space Mono values, in equal columns.
    private func monoStats(_ list: [Stat], centered: Bool = false, size: CGFloat = 15) -> some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(list) { stat in
                VStack(alignment: centered ? .center : .leading, spacing: 3) {
                    Text(stat.label.uppercased()).font(.system(size: 10, weight: .bold)).tracking(1.2).opacity(0.7)
                    Text(stat.value).font(Theme.mono(size, bold: true)).lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
            }
        }
    }

    /// Hairline that separates a stats row from what's above it.
    private func rule(_ color: Color) -> some View {
        Rectangle().fill(color.opacity(0.3)).frame(height: 1)
    }

    /// Pace, heart rate, elevation or time: the stats the data-style templates show, as the
    /// editor's switches allow, at most three.
    private var dataStats: [Stat] {
        var list: [Stat] = []
        if options.showPace, let pace = activity.averagePace(unit) { list.append(Stat(value: "\(Format.pace(pace))/\(unit.symbol)", label: "pace")) }
        if let hr = activity.averageHeartrate { list.append(Stat(value: "\(Int(hr.rounded())) bpm", label: "avg hr")) }
        // A flat run (track, treadmill) shows its time instead of "+0".
        if options.showElevation && activity.totalElevationGain >= 1 {
            list.append(Stat(value: "+\(Format.elevation(activity.totalElevationGain, unit))", label: "elev"))
        }
        if options.showTime { list.append(Stat(value: Format.duration(activity.movingTime), label: "time")) }
        return Array(list.prefix(3))
    }

    /// "THU 18:10", in the activity's local time.
    private var dayAndTime: String {
        let formatter = DateFormatter()
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE HH:mm"
        return formatter.string(from: activity.startDateLocal).uppercased()
    }

    private func route(width: CGFloat, showsStart: Bool = false) -> some View {
        RouteView(coordinates: activity.route, color: style.accent, lineWidth: width, showsStart: showsStart,
                  startFill: hasPhoto ? .black : style.panel)
    }

    // MARK: Templates

    private var classic: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer()
            route(width: pick(6, 5, 4)).frame(width: pick(200, 150, 110), height: pick(130, 100, 70))
            distance(pick(68, 64, 56))
            statRow()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 26).padding(.bottom, pick(30, 26, 24))
    }

    /// Photo (or a large route) on top; name, distance and stats on a solid panel below a rule.
    private var headline: some View {
        VStack(spacing: 0) {
            if hasPhoto {
                Spacer()
            } else {
                route(width: pick(7, 6, 5), showsStart: true)
                    .padding(.horizontal, 48).padding(.vertical, pick(56, 28, 20))
            }
            VStack(alignment: .leading, spacing: pick(14, 12, 10)) {
                HStack(alignment: .firstTextBaseline) {
                    Text(activity.name.uppercased())
                        .font(.system(size: 13, weight: .bold))
                        .tracking(1.2)
                        .lineLimit(1)
                    Spacer()
                    Text(Format.shortDate(activity.startDateLocal))
                        .font(.system(size: 13, weight: .medium))
                        .opacity(0.7)
                }
                Rectangle().fill(style.ink.opacity(0.2)).frame(height: 1)
                HStack(alignment: .center) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(Format.distance(activity.distance, unit)).font(Theme.display(pick(60, 52, 44)))
                        Text(unit.symbol).font(Theme.display(pick(22, 19, 16)))
                    }
                    .tracking(-1.2)
                    Spacer()
                    if hasPhoto { route(width: 4).frame(width: 84, height: 60) }
                }
                if !stats.isEmpty { statRow() }
            }
            .padding(.horizontal, 24).padding(.top, pick(20, 16, 14)).padding(.bottom, pick(28, 22, 18))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(style.panel)
            .foregroundStyle(style.ink)
        }
    }

    /// Photo on top, untouched; name, distance and stats on a solid card below.
    private var card: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                if !hasPhoto {
                    route(width: pick(6, 5, 4), showsStart: true)
                        .padding(.horizontal, 56).padding(.vertical, pick(48, 30, 22))
                }
                Text(Format.shortDate(activity.startDateLocal).uppercased())
                    .font(Theme.mono(11, bold: true))
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(.black.opacity(hasPhoto ? 0.55 : 0.25), in: .rect(cornerRadius: 4))
                    .foregroundStyle(.white)
                    .padding(16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            VStack(alignment: .leading, spacing: pick(14, 10, 8)) {
                Text(activity.name)
                    .font(Theme.display(pick(22, 20, 18)))
                    .lineLimit(1)
                HStack(alignment: .lastTextBaseline) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(Format.distance(activity.distance, unit)).font(Theme.display(pick(54, 46, 38)))
                        Text(unit.symbol).font(Theme.display(pick(20, 17, 15)))
                    }
                    .tracking(-1)
                    .foregroundStyle(style.accent)
                    Spacer()
                    if hasPhoto && !activity.route.isEmpty {
                        route(width: 3).frame(width: pick(70, 60, 50), height: pick(48, 40, 32))
                    }
                }
                if !dataStats.isEmpty {
                    rule(style.ink)
                    monoStats(dataStats)
                }
            }
            .padding(.horizontal, 22).padding(.top, pick(20, 16, 12)).padding(.bottom, pick(26, 18, 14))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(style.panel)
            .foregroundStyle(style.ink)
        }
    }

    /// A round distance badge in the corner; the name and stats along the bottom.
    private var stamp: some View {
        let badge: CGFloat = pick(96, 84, 76)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Text(dayAndTime).font(Theme.mono(12, bold: true)).padding(.top, 6)
                Spacer()
                VStack(spacing: 0) {
                    Text(Format.distance(activity.distance, unit)).font(Theme.mono(badge * 0.24, bold: true))
                        .minimumScaleFactor(0.6).lineLimit(1)
                    Text(unit.symbol.uppercased()).font(.system(size: badge * 0.13, weight: .bold)).tracking(1.5)
                }
                .padding(10)
                .frame(width: badge, height: badge)
                .background(Circle().fill(hasPhoto ? Color.black.opacity(0.5) : style.panel))
                .overlay(Circle().strokeBorder(style.accent, lineWidth: 2.5))
            }
            Spacer()
            Text(activity.name)
                .font(Theme.display(pick(28, 24, 22)))
                .tracking(-0.4)
                .lineLimit(2)
                .shadow(color: .black.opacity(hasPhoto ? 0.25 : 0), radius: 6, y: 2)
                .padding(.bottom, 12)
            if !dataStats.isEmpty {
                rule(ink).padding(.bottom, 10)
                monoStats(dataStats)
            }
        }
        .padding(.horizontal, 22).padding(.top, 22).padding(.bottom, pick(28, 22, 20))
    }

    /// Inside a thin frame: the name, a centered distance and the route, or a running-track
    /// oval for runs without GPS.
    private var track: some View {
        VStack(spacing: 0) {
            HStack {
                Text(activity.kind.rawValue.uppercased())
                Spacer()
                Text(dayAndTime)
            }
            .font(Theme.mono(11, bold: true))
            .tracking(0.6)
            Spacer()
            VStack(spacing: pick(10, 8, 6)) {
                Text(activity.name.uppercased())
                    .font(.system(size: 12, weight: .bold))
                    .tracking(2)
                    .foregroundStyle(style.accent)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .shadow(color: .black.opacity(hasPhoto ? 0.6 : 0), radius: 4)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(Format.distance(activity.distance, unit)).font(Theme.display(pick(64, 56, 48)))
                    Text(unit.symbol).font(Theme.display(pick(22, 20, 17)))
                }
                .tracking(-1.2)
                .shadow(color: .black.opacity(hasPhoto ? 0.25 : 0), radius: 6, y: 2)
                Group {
                    if activity.route.isEmpty {
                        TrackOval()
                            .stroke(style.accent, style: StrokeStyle(lineWidth: 3))
                            .overlay(alignment: .topLeading) {
                                GeometryReader { geo in
                                    Circle().fill(ink)
                                        .frame(width: 8, height: 8)
                                        .position(x: geo.size.width * 0.3, y: 0)
                                }
                            }
                            .frame(width: pick(120, 104, 90), height: pick(40, 34, 30))
                    } else {
                        route(width: 4, showsStart: true).frame(width: pick(170, 120, 90), height: pick(120, 80, 54))
                    }
                }
                .padding(.top, pick(8, 4, 2))
            }
            Spacer()
            if !dataStats.isEmpty {
                rule(ink).padding(.bottom, 10)
                monoStats(dataStats, centered: true, size: 14)
            }
        }
        .padding(14)
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(ink.opacity(0.45), lineWidth: 1))
        .padding(12)
    }

    private var routeLayout: some View {
        VStack(alignment: .leading, spacing: 0) {
            distance(pick(50, 44, 40)).padding(.top, pick(70, 26, 22))
            route(width: pick(6, 5, 4), showsStart: true)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, pick(28, 16, 12))
            statRow()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 26).padding(.bottom, pick(30, 24, 22))
    }

    /// Big numbers stacked down the left edge beside an accent rule.
    private var stack: some View {
        let items = [Stat(value: "\(Format.distance(activity.distance, unit)) \(unit.symbol)", label: "distance")] + stats
        return VStack(alignment: .leading, spacing: 0) {
            Spacer()
            HStack(alignment: .top, spacing: 16) {
                Rectangle().fill(style.accent).frame(width: 3)
                VStack(alignment: .leading, spacing: pick(18, 10, 6)) {
                    ForEach(items) { item in
                        VStack(alignment: .leading, spacing: 0) {
                            Text(item.value).font(Theme.display(pick(38, 34, 28))).tracking(-0.8).monospacedDigit()
                            Text(item.label.uppercased()).font(.system(size: 11, weight: .bold)).tracking(1.4).opacity(0.75)
                        }
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .shadow(color: .black.opacity(hasPhoto ? 0.25 : 0), radius: 6, y: 2)
            if options.size == .story {
                route(width: 4).frame(width: 96, height: 72).padding(.top, 28).padding(.leading, 19)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 26).padding(.bottom, pick(40, 30, 24))
    }

    private var splitsLayout: some View {
        VStack(alignment: .leading, spacing: 14) {
            Spacer()
            distance(pick(58, 56, 48))
            SplitBars(splits: activity.fullSplits(unit), barColor: ink.opacity(0.85), accent: style.accent, spacing: 5)
                .frame(height: pick(110, 110, 80))
            HStack {
                Text("\(unit.splitName) 1")
                Spacer()
                if let fastest = activity.fastestSplit(unit), let pace = fastest.pace(unit) {
                    Text("Fastest: \(unit.splitName) \(fastest.split) · \(Format.pace(pace))")
                }
            }
            .font(.system(size: 13, weight: .medium))
            .opacity(0.9)
        }
        .padding(.horizontal, 26).padding(.bottom, pick(30, 26, 22))
    }

    /// Elevation as a filled profile with the pace line over it (higher line = faster).
    private var climb: some View {
        let splits = activity.fullSplits(unit)
        let profile = Array(activity.elevationProfile(unit).prefix(splits.count + 1))
        let speeds = splits.compactMap { $0.pace(unit) }.map { -$0 }
        return VStack(alignment: .leading, spacing: pick(12, 10, 8)) {
            Spacer()
            distance(pick(56, 48, 40))
            HStack(spacing: 14) {
                HStack(spacing: 6) {
                    Capsule().fill(style.accent).frame(width: 14, height: 3)
                    Text("Pace")
                }
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 2).fill(ink.opacity(0.35)).frame(width: 12, height: 10)
                    Text("Elevation")
                }
                Spacer()
                Text("+\(Format.elevation(activity.totalElevationGain, unit))")
            }
            .font(.system(size: 13, weight: .semibold))
            ZStack {
                ChartArea(values: profile)
                    .fill(LinearGradient(colors: [ink.opacity(0.4), ink.opacity(0.08)], startPoint: .top, endPoint: .bottom))
                ChartLine(values: speeds)
                    .stroke(style.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    .padding(.vertical, 12)
            }
            .frame(height: pick(140, 110, 80))
            HStack {
                Text("\(unit.splitName) 1")
                Spacer()
                Text("\(unit.splitName) \(splits.count)")
            }
            .font(.system(size: 12, weight: .medium))
            .opacity(0.75)
            if !stats.isEmpty && options.size != .square { statRow().padding(.top, 6) }
        }
        .padding(.horizontal, 26).padding(.bottom, pick(30, 24, 20))
    }

    private var heart: some View {
        let rates = activity.splitHeartRates(unit)
        var items: [Stat] = []
        if let max = activity.maxHeartrate { items.append(Stat(value: "\(Int(max.rounded())) bpm", label: "max")) }
        items.append(Stat(value: "\(Format.distance(activity.distance, unit)) \(unit.symbol)", label: "distance"))
        if options.showTime { items.append(Stat(value: Format.duration(activity.movingTime), label: "time")) }
        return VStack(alignment: .leading, spacing: 8) {
            Spacer()
            HStack(spacing: 6) {
                Image(systemName: "heart.fill").foregroundStyle(heartColor)
                Text("AVG HEART RATE").tracking(1.4)
            }
            .font(.system(size: 12, weight: .bold))
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(Int((activity.averageHeartrate ?? 0).rounded()))").font(Theme.display(pick(84, 72, 60)))
                Text("bpm").font(Theme.display(pick(26, 22, 20)))
            }
            .tracking(-1.6)
            .shadow(color: .black.opacity(hasPhoto ? 0.25 : 0), radius: 6, y: 2)
            if rates.count > 1 {
                ChartLine(values: rates)
                    .stroke(heartColor, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    .frame(height: pick(80, 60, 40))
                    .padding(.vertical, pick(10, 6, 4))
            }
            statRow(items).padding(.top, pick(6, 4, 2))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 26).padding(.bottom, pick(30, 24, 20))
    }

    private var minimal: some View {
        let parts = ["\(Format.distance(activity.distance, unit)) \(unit.symbol)"] + stats.map(\.value)
        return Text(parts.joined(separator: "  ·  "))
            .font(.system(size: 16, weight: .semibold))
            .monospacedDigit()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24).padding(.vertical, 20)
            .background(hasPhoto ? Color.black.opacity(0.55) : style.panel)
            .foregroundStyle(hasPhoto ? .white : style.ink)
            .frame(maxHeight: .infinity, alignment: .bottom)
    }
}

enum GraphicRenderer {
    /// Renders the graphic at 3×: 1080 pixels wide.
    @MainActor
    static func render(_ activity: Activity, options: GraphicOptions) -> UIImage? {
        let renderer = ImageRenderer(content: GraphicCanvas(activity: activity, options: options))
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }
}
