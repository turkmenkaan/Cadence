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
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header.id("top")
                    filterRow
                    content
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .onChange(of: store.page) { reader.scrollTo("top", anchor: .top) }
        }
        .refreshable { await store.refresh() }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if store.isConnected && store.pageCount > 1 { PageBar() }
        }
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
        if let error = store.syncError { return error }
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
                                   : "No \(filter!.rawValue.lowercased())s on this page.")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 200)
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(visible) { activity in
                        NavigationLink(value: Route.detail(activity)) {
                            ActivityRow(activity: activity,
                                        isNew: store.page == 1 && activity.id == store.activities.first?.id)
                        }
                        .buttonStyle(.plain)
                    }
                }
                VStack(spacing: 10) {
                    Text("Pull down to sync")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.tertiary)
                    PoweredByStrava()
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 4)
            }
        }
    }
}

/// Page buttons pinned under the list: ‹ 1 2 3 … ›, ten activities a page.
private struct PageBar: View {
    @Environment(ActivityStore.self) private var store

    var body: some View {
        VStack(spacing: 6) {
            if let error = store.pageError {
                Text(error)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.heart)
                    .multilineTextAlignment(.center)
            }
            HStack(spacing: 2) {
                arrow("chevron.left", label: "Previous page", to: store.page - 1)
                Spacer(minLength: 0)
                ForEach(Array(ActivityStore.pageButtons(current: store.page, count: store.pageCount).enumerated()),
                        id: \.offset) { _, number in
                    if let number { pageButton(number) } else {
                        Text("…")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.tertiary)
                            .frame(width: 28, height: 44)
                            .accessibilityHidden(true)
                    }
                }
                Spacer(minLength: 0)
                arrow("chevron.right", label: "Next page", to: store.page + 1)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity)
        .background(Theme.ground)
        .overlay(alignment: .top) { Rectangle().fill(Theme.raised).frame(height: 1) }
    }

    private func pageButton(_ number: Int) -> some View {
        let isCurrent = number == store.page
        return Button { go(to: number) } label: {
            ZStack {
                Circle().fill(isCurrent ? Theme.accent : Theme.surface)
                if store.isLoadingPage && pending == number {
                    ProgressView().controlSize(.small)
                } else {
                    Text("\(number)")
                        .font(.system(size: 15, weight: isCurrent ? .bold : .semibold))
                        .monospacedDigit()
                        .foregroundStyle(isCurrent ? Theme.onAccent : Theme.text)
                }
            }
            .frame(width: 38, height: 38)
            .frame(width: 44, height: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(store.isLoadingPage)
        .accessibilityLabel("Page \(number)")
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }

    private func arrow(_ symbol: String, label: String, to number: Int) -> some View {
        Button { go(to: number) } label: {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .foregroundStyle(isAvailable(number) ? Theme.text : Theme.mutedBar)
        .disabled(!isAvailable(number) || store.isLoadingPage)
        .accessibilityLabel(label)
    }

    @State private var pending: Int?

    private func isAvailable(_ number: Int) -> Bool {
        (1...store.pageCount).contains(number)
    }

    private func go(to number: Int) {
        pending = number
        Task {
            await store.showPage(number)
            pending = nil
        }
    }
}

private struct ActivityRow: View {
    let activity: Activity
    let isNew: Bool
    @AppStorage(DistanceUnit.storageKey) private var unit: DistanceUnit = .regionDefault

    var body: some View {
        HStack(spacing: 14) {
            Group {
                if activity.route.isEmpty {
                    // No GPS (treadmill, track or manual entry): show the sport instead.
                    Image(systemName: activity.kind.symbol)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Theme.tertiary)
                } else {
                    RouteView(coordinates: activity.route, lineWidth: 2.5, showsStart: false)
                }
            }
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
    @AppStorage(DistanceUnit.storageKey) private var unit: DistanceUnit = .regionDefault
    @Environment(ActivityStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var isDisconnecting = false

    var body: some View {
        NavigationStack {
            List {
                Section("Units") {
                    Picker("Distance", selection: $unit) {
                        ForEach(DistanceUnit.allCases) { Text($0.title).tag($0) }
                    }
                }
                Section {
                    Button(role: .destructive) {
                        isDisconnecting = true
                        Task {
                            await store.disconnect()
                            dismiss()
                        }
                    } label: {
                        HStack {
                            Text("Disconnect Strava")
                            if isDisconnecting { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(isDisconnecting)
                } header: {
                    if let name = store.athleteName { Text("Strava · \(name)") } else { Text("Strava") }
                } footer: {
                    Text("Signs Cadence out of Strava and deletes the activities saved on this iPhone.")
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
