import SwiftUI

struct ActivityListView: View {
    @Environment(ActivityStore.self) private var store
    @State private var filter: Activity.Kind?
    @State private var showsSettings = false

    private let filters: [Activity.Kind?] = [nil, .run, .ride, .walk]

    private var visible: [Activity] {
        guard let filter else { return store.activities }
        return store.activities.filter { $0.kind == filter }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                filterRow
                content
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .refreshable { await store.refresh() }
        .background(Theme.ground)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showsSettings) { SettingsView() }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Your activities")
                    .font(Theme.display(30))
                    .tracking(-0.6)
                    .accessibilityAddTraits(.isHeader)
                Text(syncStatus)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.secondary)
            }
            Spacer()
            Button { showsSettings = true } label: {
                Image(systemName: "person.crop.circle")
                    .font(.system(size: 24))
                    .foregroundStyle(Theme.text)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Profile and settings")
            .padding(.trailing, -8)
        }
    }

    private var syncStatus: String {
        if store.isSampleData { return "Sample data · Strava sign-in comes next" }
        guard let synced = store.lastSynced else { return "Syncing with Strava…" }
        return "Synced with Strava · \(synced.formatted(.relative(presentation: .named)))"
    }

    private var filterRow: some View {
        HStack(spacing: 8) {
            ForEach(filters, id: \.self) { kind in
                Button(kind?.rawValue ?? "All") { filter = kind }
                    .buttonStyle(PillButtonStyle(isOn: filter == kind))
                    .accessibilityAddTraits(filter == kind ? .isSelected : [])
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch store.state {
        case .loading:
            ProgressView().frame(maxWidth: .infinity, minHeight: 200)
        case .failed(let message):
            Text(message)
                .foregroundStyle(Theme.secondary)
                .frame(maxWidth: .infinity, minHeight: 200)
        case .loaded:
            if visible.isEmpty {
                Text(filter == nil ? "No activities yet. Record one in Strava and pull down to sync."
                                   : "No \(filter!.rawValue.lowercased())s in your recent activities.")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 200)
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(visible) { activity in
                        NavigationLink(value: Route.detail(activity)) {
                            ActivityRow(activity: activity, isNew: activity.id == store.activities.first?.id)
                        }
                        .buttonStyle(.plain)
                    }
                }
                Text("Pull down to sync · Powered by Strava")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.tertiary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
            }
        }
    }
}

private struct ActivityRow: View {
    let activity: Activity
    let isNew: Bool
    @AppStorage(DistanceUnit.storageKey) private var unit: DistanceUnit = .regionDefault

    var body: some View {
        HStack(spacing: 14) {
            RouteView(coordinates: activity.route, lineWidth: 2.5, showsStart: false)
                .padding(10)
                .frame(width: 60, height: 60)
                .background(Theme.raised, in: .rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(activity.name)
                        .font(.system(size: 16, weight: .semibold))
                        .lineLimit(1)
                    if isNew {
                        Text("New")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.onAccent)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Theme.accent, in: .rect(cornerRadius: 6))
                    }
                }
                Text(Format.when(activity.startDateLocal))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.secondary)
                HStack(spacing: 14) {
                    (Text(Format.distance(activity.distance, unit)).foregroundStyle(Theme.text).fontWeight(.semibold) + Text(" \(unit.symbol)"))
                    Text(Format.duration(activity.movingTime))
                    if let pace = activity.averagePace(unit) { Text("\(Format.pace(pace)) /\(unit.symbol)") }
                }
                .font(.system(size: 13))
                .monospacedDigit()
                .foregroundStyle(Color(hex: 0xC9CCD2))
                .padding(.top, 3)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.tertiary)
        }
        .padding(.vertical, 12).padding(.leading, 12).padding(.trailing, 14)
        .background(Theme.surface, in: .rect(cornerRadius: 16))
        .contentShape(.rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}

struct SettingsView: View {
    @AppStorage("hasStarted") private var hasStarted = false
    @AppStorage(DistanceUnit.storageKey) private var unit: DistanceUnit = .regionDefault
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Units") {
                    Picker("Distance", selection: $unit) {
                        ForEach(DistanceUnit.allCases) { Text($0.title).tag($0) }
                    }
                }
                Section {
                    Button("Disconnect Strava", role: .destructive) {
                        hasStarted = false
                        dismiss()
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium])
    }
}
