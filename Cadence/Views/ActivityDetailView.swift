import MapKit
import SwiftUI

struct ActivityDetailView: View {
    @State private var activity: Activity
    @State private var isLoadingSplits = false
    @Environment(ActivityStore.self) private var store
    @AppStorage(DistanceUnit.storageKey) private var unit: DistanceUnit = .regionDefault

    init(activity: Activity) {
        _activity = State(initialValue: activity)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                titleRow
                map
                statsGrid
                if isLoadingSplits {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("Loading splits…").font(.system(size: 13)).foregroundStyle(Theme.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 64)
                }
                if !activity.fullSplits(unit).isEmpty { splitsSection }
                if elevationProfile.count > 2 { elevationSection }
                if heartRates.count > 1 { heartRateSection }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .background(Theme.ground)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: activity.id) {
            isLoadingSplits = activity.splitsMetric == nil && store.isConnected
            activity = await store.detailed(activity)
            isLoadingSplits = false
        }
        .safeAreaInset(edge: .bottom) {
            NavigationLink(value: Route.editor(activity)) {
                Text("Create graphic")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Theme.onAccent)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(Theme.accent, in: .rect(cornerRadius: 14))
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .background(Theme.ground)
        }
    }

    private var titleRow: some View {
        HStack(alignment: .lastTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(activity.name)
                    .font(Theme.display(28))
                    .tracking(-0.5)
                    .accessibilityAddTraits(.isHeader)
                Text(Format.when(activity.startDateLocal))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.secondary)
            }
            Spacer()
            Link("View on Strava", destination: URL(string: "https://www.strava.com/activities/\(activity.id)")!)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.strava)
                .frame(minHeight: 44)
        }
    }

    @ViewBuilder private var map: some View {
        let coordinates = activity.route.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
        if coordinates.count > 1 {
            Map(initialPosition: .automatic, interactionModes: []) {
                MapPolyline(coordinates: coordinates)
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            }
            .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
            .frame(height: 170)
            .clipShape(.rect(cornerRadius: 16))
            .accessibilityLabel("Route map")
        }
    }

    private struct Stat: Identifiable {
        let label: String, value: String, unit: String
        var id: String { label }
    }

    private var stats: [Stat] {
        var list = [
            Stat(label: "Distance", value: Format.distance(activity.distance, unit), unit: " \(unit.symbol)"),
            Stat(label: "Moving time", value: Format.duration(activity.movingTime), unit: ""),
        ]
        if let pace = activity.averagePace(unit) { list.append(Stat(label: "Avg pace", value: Format.pace(pace), unit: " /\(unit.symbol)")) }
        list.append(Stat(label: "Elevation", value: Format.elevationValue(activity.totalElevationGain, unit), unit: " \(unit.elevationSymbol)"))
        if let hr = activity.averageHeartrate { list.append(Stat(label: "Avg HR", value: "\(Int(hr.rounded()))", unit: " bpm")) }
        if let spm = activity.stepsPerMinute { list.append(Stat(label: "Cadence", value: "\(spm)", unit: " spm")) }
        return list
    }

    private var statsGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(stats) { stat in
                VStack(alignment: .leading, spacing: 2) {
                    Text(stat.label)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.secondary)
                    (Text(stat.value).font(Theme.display(20)) +
                     Text(stat.unit).font(.system(size: 13, weight: .medium)).foregroundStyle(Color(hex: 0xC9CCD2)))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12).padding(.vertical, 10)
                .background(Theme.surface, in: .rect(cornerRadius: 12))
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var splitsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Splits").font(.system(size: 15, weight: .semibold))
                Spacer()
                if let fastest = activity.fastestSplit(unit), let pace = fastest.pace(unit) {
                    Text("Fastest: \(unit.splitName) \(fastest.split) · \(Format.pace(pace))")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.secondary)
                }
            }
            SplitBars(splits: activity.fullSplits(unit))
                .frame(height: 64)
            HStack {
                ForEach(activity.fullSplits(unit), id: \.split) { split in
                    Text("\(split.split)").frame(maxWidth: .infinity)
                }
            }
            .font(.system(size: 11))
            .monospacedDigit()
            .foregroundStyle(Theme.tertiary)
            .accessibilityHidden(true)
        }
    }

    private var elevationProfile: [Double] {
        activity.elevationProfile(unit)
    }

    private var elevationSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Elevation").font(.system(size: 15, weight: .semibold))
                Spacer()
                Text("+\(Format.elevation(activity.totalElevationGain, unit)) gain")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondary)
            }
            ZStack {
                ChartArea(values: elevationProfile)
                    .fill(LinearGradient(colors: [Theme.secondary.opacity(0.45), Theme.secondary.opacity(0.05)],
                                         startPoint: .top, endPoint: .bottom))
                ChartLine(values: elevationProfile)
                    .stroke(Theme.text.opacity(0.8), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            .frame(height: 56)
            .accessibilityHidden(true)
        }
    }

    private var heartRates: [Double] {
        activity.splitHeartRates(unit)
    }

    private var heartRateSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Heart rate").font(.system(size: 15, weight: .semibold))
                Spacer()
                Text(heartRateSummary)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondary)
            }
            ChartLine(values: heartRates)
                .stroke(Theme.heart, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                .frame(height: 44)
                .accessibilityHidden(true)
        }
    }

    private var heartRateSummary: String {
        var parts: [String] = []
        if let avg = activity.averageHeartrate { parts.append("Avg \(Int(avg.rounded()))") }
        if let max = activity.maxHeartrate { parts.append("Max \(Int(max.rounded()))") }
        return parts.joined(separator: " · ") + " bpm"
    }
}
