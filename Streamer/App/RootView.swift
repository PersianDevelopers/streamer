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

        TabView(selection: $model.selectedTab) {
            Tab("Library", systemImage: "square.stack.fill", value: AppTab.library) {
                NavigationStack(path: $model.libraryPath) { LibraryView() }
                    .miniPlayerAccessory(isVisible: player.currentTrack != nil)
            }
            Tab("Settings", systemImage: "gearshape", value: AppTab.settings) {
                NavigationStack { SettingsView() }
                    .miniPlayerAccessory(isVisible: player.currentTrack != nil)
            }
            Tab(value: AppTab.search, role: .search) {
                NavigationStack { SearchView() }
                    .miniPlayerAccessory(isVisible: player.currentTrack != nil)
            }
        }
        .modifier(TabAccessoryModifier(isVisible: player.currentTrack != nil))
        .sheet(isPresented: $model.isNowPlayingPresented) {
            NowPlayingView()
        }
        .preferredColorScheme(model.appearance == .system ? nil : (model.appearance == .dark ? .dark : .light))
        .banner($player.bannerMessage)
    }
}

private extension View {
    /// iOS 18–26.0: the mini player sits in each tab's bottom safe area.
    /// iOS 26.1+: `TabAccessoryModifier` puts it in the system accessory slot.
    func miniPlayerAccessory(isVisible: Bool) -> some View {
        modifier(MiniPlayerInsetModifier(isVisible: isVisible))
    }
}

private struct MiniPlayerInsetModifier: ViewModifier {
    let isVisible: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.1, *) {
            content
        } else {
            content
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if isVisible { MiniPlayerView() }
                }
        }
    }
}

/// Applied to the `TabView` itself (the accessory API is a TabView modifier).
private struct TabAccessoryModifier: ViewModifier {
    let isVisible: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.1, *) {
            content
                .tabViewBottomAccessory(isEnabled: isVisible) { MiniPlayerView() }
                .tabBarMinimizeBehavior(.onScrollDown)
        } else {
            content
        }
    }
}
