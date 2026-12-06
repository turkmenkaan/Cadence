import SwiftUI

@main
struct CadenceApp: App {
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
    @State private var path: [Route] = []
    @Environment(ActivityStore.self) private var store

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if store.isConnected {
                    ActivityListView()
                } else {
                    WelcomeView(onTrySample: { activity in path.append(.editor(activity)) })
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
        // Leaves any sample run open on screen when the person connects or disconnects.
        .onChange(of: store.isConnected) { path = [] }
    }
}
