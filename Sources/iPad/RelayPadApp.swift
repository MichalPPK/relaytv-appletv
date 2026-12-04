import SwiftUI
import AVFoundation

@main
struct RelayPadApp: App {
    @State private var model = AppModel()

    init() {
        // Sound plays even with the silent switch on, like any video app.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
    }

    var body: some Scene {
        WindowGroup {
            PadRootView()
                .environment(model)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}

enum PadSection: String, CaseIterable, Identifiable, Hashable {
    case live, guide, movies, shows, search, settings
    var id: String { rawValue }

    var title: String {
        switch self {
        case .live: return "Live TV"
        case .guide: return "Guide"
        case .movies: return "Movies"
        case .shows: return "Shows"
        case .search: return "Search"
        case .settings: return "Settings"
        }
    }

    var icon: String {
        switch self {
        case .live: return "tv"
        case .guide: return "list.bullet.rectangle"
        case .movies: return "film"
        case .shows: return "play.rectangle.on.rectangle"
        case .search: return "magnifyingglass"
        case .settings: return "gearshape"
        }
    }

    /** ⌘1 to ⌘6. */
    var key: KeyEquivalent { KeyEquivalent(Character("\((PadSection.allCases.firstIndex(of: self) ?? 0) + 1)")) }
}

/** Sidebar with the sections, the chosen section on the right. Hide the sidebar for more room. */
@MainActor struct PadRootView: View {
    @Environment(AppModel.self) private var model
    @State private var splashDone = false
    @State private var columns: NavigationSplitViewVisibility = .all

    private var section: Binding<PadSection?> {
        Binding(get: { PadSection(rawValue: model.settings.lastTab) ?? .live },
                set: { model.settings.lastTab = ($0 ?? .live).rawValue })
    }

    var body: some View {
        @Bindable var m = model
        ZStack {
            Theme.background
            if !splashDone {
                SplashView(picture: model.settings.splash)
            } else if model.sources.isEmpty {
                NavigationStack { WelcomeView() }
            } else {
                NavigationSplitView(columnVisibility: $columns) {
                    List(PadSection.allCases, selection: section) { s in
                        Label(s.title, systemImage: s.icon).tag(s)
                    }
                    .navigationTitle("PRX RelayTV")
                    .navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 280)
                } detail: {
                    detail(section.wrappedValue ?? .live)
                }
                .background { shortcuts }
            }
        }
        .fullScreenCover(item: $m.nowPlaying) { req in
            PadPlayerScreen(request: req).environment(model)
        }
        .sheet(item: $m.pinPrompt) { p in
            PinSheet(prompt: p).environment(model)
        }
        .modifier(SaveOnChange())
        .task {
            model.start()
            try? await Task.sleep(nanoseconds: 1_400_000_000)
            withAnimation(.easeOut(duration: 0.4)) { splashDone = true }
        }
    }

    @ViewBuilder private func detail(_ s: PadSection) -> some View {
        // Search and Settings bring their own navigation stack.
        switch s {
        case .live: NavigationStack { PadLiveView() }
        case .guide: NavigationStack { PadGuideView() }
        case .movies: NavigationStack { PadVodView(shows: false) }
        case .shows: NavigationStack { PadVodView(shows: true) }
        case .search: SearchScreen()
        case .settings: SettingsScreen()
        }
    }

    /** Keyboard: ⌘1–⌘6 switch sections, ⌘R reloads the playlists. Invisible buttons carry the shortcuts. */
    private var shortcuts: some View {
        ZStack {
            ForEach(PadSection.allCases) { s in
                Button(s.title) { section.wrappedValue = s }.keyboardShortcut(s.key, modifiers: .command)
            }
            Button("Reload") { Task { await model.reloadChannels() } }.keyboardShortcut("r", modifiers: .command)
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .accessibilityHidden(true)
    }
}
