import SwiftUI

/// The app shell: onboarding branch, tab bar, mini player and the Now Playing
/// sheet.
struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.needsOnboarding {
            OnboardingView()
        } else {
            mainTabs
        }
    }

    @ViewBuilder
    private var mainTabs: some View {
        @Bindable var model = model
        @Bindable var player = model.player

        TabView {
            Tab("Library", systemImage: "square.stack.fill") {
                NavigationStack { LibraryView() }
                    .miniPlayerAccessory(isVisible: player.currentTrack != nil)
            }
            Tab("Settings", systemImage: "gearshape") {
                NavigationStack { SettingsView() }
                    .miniPlayerAccessory(isVisible: player.currentTrack != nil)
            }
            Tab(role: .search) {
                NavigationStack { SearchView() }
                    .miniPlayerAccessory(isVisible: player.currentTrack != nil)
            }
        }
        .sheet(isPresented: $model.isNowPlayingPresented) {
            NowPlayingView()
        }
        .preferredColorScheme(model.appearance == .system ? nil : (model.appearance == .dark ? .dark : .light))
        .banner($player.bannerMessage)
    }
}

private extension View {
    /// Mini player placement: the system bottom accessory on iOS 26+, a
    /// bottom safe-area inset on iOS 18–25.
    func miniPlayerAccessory(isVisible: Bool) -> some View {
        modifier(MiniPlayerAccessoryModifier(isVisible: isVisible))
    }
}

private struct MiniPlayerAccessoryModifier: ViewModifier {
    let isVisible: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .tabViewBottomAccessory {
                    if isVisible { MiniPlayerView() }
                }
                .tabBarMinimizeBehavior(.onScrollDown)
        } else {
            content
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if isVisible { MiniPlayerView() }
                }
        }
    }
}