import SwiftUI

@main
struct StreamerApp: App {
    @State private var model = AppModel.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .onChange(of: scenePhase) { _, phase in
                    if phase != .active { model.savePlaybackState() }
                    if phase == .active { Task { await model.account.refreshIfNeeded() } }
                }
        }
    }
}