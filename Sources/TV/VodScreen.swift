import SwiftUI

/** Movies or shows from Xtream logins: categories on the left, posters on the right. */
@MainActor struct VodScreen: View {
    @Environment(AppModel.self) private var model
    let shows: Bool
    @State private var opened: VodItem?

    private var browser: VodBrowser { shows ? model.shows : model.movies }
    private var current: Source? {
        model.xtreamSources.first { $0.id == browser.sourceId } ?? model.xtreamSources.first
    }

    var body: some View {
        Group {
            if model.xtreamSources.isEmpty {
                EmptyNote(title: shows ? "No shows" : "No movies",
                          detail: "Movies and shows come from Xtream logins. Channels from M3U playlists are all under Live TV.")
            } else {
                HStack(alignment: .top, spacing: 40) {
                    sidebar.frame(width: 460).focusSection()
                    content.focusSection()
                }
                .padding(.horizontal, 60)
            }
        }
        .task(id: "\(current?.id ?? "-")|\(browser.generation)") {
            if let s = current { await browser.open(s) }
        }
        .sheet(item: $opened) { item in
            Group {
                if shows { ShowDetailView(show: item) } else { MovieDetailView(movie: item) }
            }
            .environment(model)
        }
    }

    private var sidebar: some View {
        List {
            if model.xtreamSources.count > 1 {
                Section("Login") {
                    ForEach(model.xtreamSources) { s in
                        Button { Task { await browser.open(s) } } label: {
                            HStack { Text(s.name); Spacer(); if s.id == current?.id { Image(systemName: "checkmark").foregroundStyle(Theme.accent) } }
                        }
                    }
                }
            }
            Section {
                pickRow(.continueWatching, "Continue watching", "play.circle")
                pickRow(.favourites, "Favourites", "star")
            }
            Section("Categories") {
                switch browser.categoryState {
                case .loading: Text("Loading…").foregroundStyle(Theme.sub)
                case .failed(let why): Text(why).foregroundStyle(Theme.sub)
                default:
                    ForEach(browser.categories) { c in pickRow(.category(c.id), c.name, nil) }
                }
            }
        }
    }

    private func pickRow(_ p: VodBrowser.Pick, _ title: String, _ icon: String?) -> some View {
        Button { Task { await browser.select(p, source: current) } } label: {
            HStack {
                if let icon { Label(title, systemImage: icon) } else { Text(title).lineLimit(1) }
                Spacer()
                if browser.pick == p { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch browser.pick {
        case .favourites?:
            grid(model.vodFavourites.filter { $0.sourceId == current?.id && ($0.streamURL.isEmpty == shows) }, empty: "Nothing in your favourites yet.")
        case .continueWatching?:
            grid(model.vodHistory.filter { $0.sourceId == current?.id && ($0.streamURL.isEmpty == shows) }, empty: "Nothing watched yet.")
        default:
            switch browser.itemState {
            case .loading: ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let why): EmptyNote(title: "Could not load this category", detail: why)
            default:
                grid(model.settings.sortAtoZ ? VodSort.sorted(browser.items) { $0.title } : browser.items, empty: "Nothing in this category.")
            }
        }
    }

    @ViewBuilder private func grid(_ items: [VodItem], empty: String) -> some View {
        if items.isEmpty {
            EmptyNote(title: empty)
        } else {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 230, maximum: 260), spacing: 40)], spacing: 50) {
                    ForEach(items) { item in
                        PosterButton(item: item) { opened = item }
                    }
                }
                .padding(30)
            }
        }
    }
}

@MainActor struct PosterButton: View {
    let item: VodItem
    let action: () -> Void

    private var meta: String { [item.year, item.rating.map { "★ \($0)" }].compactMap { $0 }.joined(separator: "  ·  ") }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: action) {
                ZStack {
                    Theme.panel2
                    if let p = item.poster, let u = URL(string: p) {
                        AsyncImage(url: u) { $0.resizable().scaledToFill() } placeholder: { Text(item.title).font(.caption).padding() }
                    } else {
                        Text(item.title).font(.caption).multilineTextAlignment(.center).padding()
                    }
                }
                .frame(width: 230, height: 345)
                .clipped()
            }
            .buttonStyle(.card)
            Text(item.title).font(.caption).lineLimit(1).frame(width: 230, alignment: .leading)
            if !meta.isEmpty { Text(meta).font(.caption2).foregroundStyle(Theme.sub) }
        }
    }
}

