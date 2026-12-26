import SwiftUI

@MainActor struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var splashDone = false

    var body: some View {
        @Bindable var m = model
        ZStack {
            Theme.background
            if !splashDone {
                SplashView(picture: model.settings.splash)
            } else if model.sources.isEmpty {
                NavigationStack { WelcomeView() }
            } else {
                TabView(selection: $m.settings.lastTab) {
                    LiveView().tabItem { Label("Live TV", systemImage: "tv") }.tag("live")
                    GuideView().tabItem { Label("Guide", systemImage: "list.bullet.rectangle") }.tag("guide")
                    VodScreen(shows: false).tabItem { Label("Movies", systemImage: "film") }.tag("movies")
                    VodScreen(shows: true).tabItem { Label("Shows", systemImage: "play.rectangle.on.rectangle") }.tag("shows")
                    SearchScreen().tabItem { Label("Search", systemImage: "magnifyingglass") }.tag("search")
                    SettingsScreen().tabItem { Label("Settings", systemImage: "gearshape") }.tag("settings")
                }
            }
        }
        .playerCover(model) { req in
            if req.kind == .multi { MultiViewScreen(request: req) } else { PlayerScreen(request: req) }
        }
        .modifier(AppPlumbing())
        .task {
            if ShotMode.apply(to: model) { splashDone = true; return }
            model.start()
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            withAnimation(.easeOut(duration: 0.4)) { splashDone = true }
        }
    }
}

