import SwiftUI

@main
struct SplitframeApp: App {
    @State private var store = ActivityStore()

    init() {
        Theme.registerFonts()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}

/// Routes inside the main navigation stack.
enum Route: Hashable {
    case detail(Activity)
    case editor(Activity)
}

struct RootView: View {
    /// Set once the person gets past the welcome screen. Replaced by a real Strava
    /// session when sign-in is added.
    @AppStorage("hasStarted") private var hasStarted = false
    @State private var path: [Route] = []
    @Environment(ActivityStore.self) private var store

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if hasStarted {
                    ActivityListView()
                } else {
                    WelcomeView(
                        onConnect: { hasStarted = true },
                        onTrySample: { activity in path.append(.editor(activity)) }
                    )
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .detail(let activity): ActivityDetailView(activity: activity)
                case .editor(let activity): EditorView(activity: activity)
                }
            }
        }
        .task { await store.refresh() }
    }
}
