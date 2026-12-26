import SwiftUI

enum AppSection: String, CaseIterable, Identifiable, Hashable {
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
    var key: KeyEquivalent { KeyEquivalent(Character("\((AppSection.allCases.firstIndex(of: self) ?? 0) + 1)")) }
}

/** The root of the iPhone, iPad and Mac apps: tabs on iPhone, a sidebar on iPad and Mac. */
@MainActor struct TouchRootView: View {
    @Environment(AppModel.self) private var model
    @State private var splashDone = false

    var body: some View {
        ZStack {
            Theme.background
            if !splashDone {
                SplashView(picture: model.settings.splash)
            } else if model.sources.isEmpty {
                NavigationStack { WelcomeView() }
            } else if Device.isPhone {
                PhoneTabs()
            } else {
                SidebarRoot()
            }
        }
        .playerCover(model) { req in
            if req.kind == .multi { MultiViewScreen(request: req) } else { TouchPlayerScreen(request: req) }
        }
        .modifier(AppPlumbing())
        .task {
            if ShotMode.apply(to: model) { splashDone = true; return }
            model.start()
            try? await Task.sleep(nanoseconds: 1_300_000_000)
            withAnimation(.easeOut(duration: 0.4)) { splashDone = true }
        }
    }
}

/** iPhone: five tabs, with movies and shows sharing one. */
@MainActor private struct PhoneTabs: View {
    @Environment(AppModel.self) private var model

    private enum Tab: Hashable { case live, guide, library, search, settings }

    private var tab: Binding<Tab> {
        Binding {
            switch AppSection(rawValue: model.settings.lastTab) ?? .live {
            case .live: return .live
            case .guide: return .guide
            case .movies, .shows: return .library
            case .search: return .search
            case .settings: return .settings
            }
        } set: { t in
            switch t {
            case .live: model.settings.lastTab = "live"
            case .guide: model.settings.lastTab = "guide"
            case .library: model.settings.lastTab = "movies"
            case .search: model.settings.lastTab = "search"
            case .settings: model.settings.lastTab = "settings"
            }
        }
    }

    var body: some View {
        TabView(selection: tab) {
            NavigationStack { TouchLiveView() }.tabItem { Label("Live TV", systemImage: "tv") }.tag(Tab.live)
            NavigationStack { TouchGuideView() }.tabItem { Label("Guide", systemImage: "list.bullet.rectangle") }.tag(Tab.guide)
            PhoneLibrary().tabItem { Label("Library", systemImage: "film") }.tag(Tab.library)
            SearchScreen().tabItem { Label("Search", systemImage: "magnifyingglass") }.tag(Tab.search)
            SettingsScreen().tabItem { Label("Settings", systemImage: "gearshape") }.tag(Tab.settings)
        }
    }
}

@MainActor private struct PhoneLibrary: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let shows = Binding(get: { model.settings.lastTab == "shows" }, set: { model.settings.lastTab = $0 ? "shows" : "movies" })
        NavigationStack {
            TouchVodView(shows: shows.wrappedValue)
                .id(shows.wrappedValue)
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        Picker("Library", selection: shows) {
                            Text("Movies").tag(false)
                            Text("Shows").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 200)
                    }
                }
        }
    }
}

/** iPad and Mac: the sections in a sidebar, the chosen one on the right. */
@MainActor private struct SidebarRoot: View {
    @Environment(AppModel.self) private var model
    @State private var columns: NavigationSplitViewVisibility = .all

    private var section: Binding<AppSection?> {
        Binding(get: { AppSection(rawValue: model.settings.lastTab) ?? .live },
                set: { if let s = $0 { model.settings.lastTab = s.rawValue } })
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            List(AppSection.allCases, selection: section) { s in
                Label(s.title, systemImage: s.icon).tag(s)
            }
            .navigationTitle("PRX RelayTV")
            .navigationSplitViewColumnWidth(min: 180, ideal: 210, max: 260)
        } detail: {
            // Search and Settings bring their own navigation stack.
            switch section.wrappedValue ?? .live {
            case .live: NavigationStack { TouchLiveView() }
            case .guide: NavigationStack { TouchGuideView() }
            case .movies: NavigationStack { TouchVodView(shows: false) }.id("movies")
            case .shows: NavigationStack { TouchVodView(shows: true) }.id("shows")
            case .search: SearchScreen()
            case .settings: SettingsScreen()
            }
        }
        #if os(iOS)
        .background { shortcuts }
        #endif
    }

    /** iPad keyboards: ⌘1–⌘6 switch sections, ⌘R reloads. Invisible buttons carry the shortcuts; the Mac has them in its menus. */
    private var shortcuts: some View {
        ZStack {
            ForEach(AppSection.allCases) { s in
                Button(s.title) { model.settings.lastTab = s.rawValue }.keyboardShortcut(s.key, modifiers: .command)
            }
            Button("Reload") { Task { await model.reloadChannels() } }.keyboardShortcut("r", modifiers: .command)
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .accessibilityHidden(true)
    }
}
