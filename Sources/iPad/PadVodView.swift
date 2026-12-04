import SwiftUI

/** Movies or shows on iPad: categories beside (or above, in narrow windows) a grid of posters. Tap a poster for details. */
@MainActor struct PadVodView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    let shows: Bool
    @State private var opened: VodItem?
    @State private var filter = ""
    @State private var pickingCategory = false

    private var browser: VodBrowser { shows ? model.shows : model.movies }
    private var current: Source? { model.xtreamSources.first { $0.id == browser.sourceId } ?? model.xtreamSources.first }

    var body: some View {
        Group {
            if model.xtreamSources.isEmpty {
                EmptyNote(title: shows ? "No shows" : "No movies",
                          detail: "Movies and shows come from Xtream logins. Channels from M3U playlists are all under Live TV.")
            } else if sizeClass == .regular {
                HStack(spacing: 0) {
                    categories.frame(width: 280)
                    Divider()
                    content
                }
            } else {
                content
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $filter, prompt: shows ? "Filter shows" : "Filter movies")
        .toolbar {
            if sizeClass != .regular && !model.xtreamSources.isEmpty {
                ToolbarItem(placement: .topBarLeading) {
                    Button { pickingCategory = true } label: { Label("Categories", systemImage: "line.3.horizontal.decrease.circle") }
                }
            }
        }
        .task(id: "\(current?.id ?? "-")|\(browser.generation)") {
            if let s = current { await browser.open(s) }
        }
        .sheet(isPresented: $pickingCategory) {
            NavigationStack {
                categories.navigationTitle("Categories").toolbar { Button("Done") { pickingCategory = false } }
            }
            .environment(model)
        }
        .sheet(item: $opened) { item in
            Group {
                if shows { ShowDetailView(show: item) } else { MovieDetailView(movie: item) }
            }
            .environment(model)
            .presentationDetents([.large])
        }
    }

    private var title: String {
        switch browser.pick {
        case .favourites?: return "Favourites"
        case .continueWatching?: return "Continue watching"
        case .category(let id)?: return browser.categories.first { $0.id == id }?.name ?? (shows ? "Shows" : "Movies")
        case nil: return shows ? "Shows" : "Movies"
        }
    }

    private var categories: some View {
        List {
            if model.xtreamSources.count > 1 {
                Section("Login") {
                    ForEach(model.xtreamSources) { s in
                        Button { Task { await browser.open(s) } } label: {
                            HStack { Text(s.name); Spacer(); if s.id == current?.id { Image(systemName: "checkmark").foregroundStyle(Theme.accent) } }
                        }
                        .foregroundStyle(Theme.text)
                    }
                }
            }
            Section {
                pickRow(.continueWatching, "Continue watching", "play.circle")
                pickRow(.favourites, "Favourites", "star")
            }
            Section("Categories") {
                switch browser.categoryState {
                case .loading: ProgressView()
                case .failed(let why): Text(why).foregroundStyle(Theme.sub)
                default: ForEach(browser.categories) { c in pickRow(.category(c.id), c.name, nil) }
                }
            }
        }
        .listStyle(.sidebar)
    }

    private func pickRow(_ p: VodBrowser.Pick, _ title: String, _ icon: String?) -> some View {
        Button {
            pickingCategory = false
            Task { await browser.select(p, source: current) }
        } label: {
            HStack {
                if let icon { Label(title, systemImage: icon) } else { Text(title).lineLimit(1) }
                Spacer()
                if browser.pick == p { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
            }
        }
        .foregroundStyle(Theme.text)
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
            default: grid(model.settings.sortAtoZ ? VodSort.sorted(browser.items) { $0.title } : browser.items, empty: "Nothing in this category.")
            }
        }
    }

    @ViewBuilder private func grid(_ items: [VodItem], empty: String) -> some View {
        let q = filter.trimmingCharacters(in: .whitespaces)
        let shown = q.isEmpty ? items : items.filter { $0.title.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        if shown.isEmpty {
            EmptyNote(title: q.isEmpty ? empty : "Nothing matches “\(q)”.")
        } else {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140, maximum: 180), spacing: 18)], spacing: 22) {
                    ForEach(shown) { item in
                        Button { opened = item } label: { PadPoster(item: item) }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button(model.isFavourite(item) ? "Remove from favourites" : "Add to favourites") { model.toggleFavourite(item) }
                                if !shows { Button("Play") { model.playMovie(item) } }
                            }
                    }
                }
                .padding(18)
            }
        }
    }
}

struct PadPoster: View {
    let item: VodItem

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                Theme.panel2
                if let p = item.poster, let u = URL(string: p) {
                    AsyncImage(url: u) { $0.resizable().scaledToFill() } placeholder: { Text(item.title).font(.caption2).padding(6) }
                } else {
                    Text(item.title).font(.caption).multilineTextAlignment(.center).padding(8)
                }
            }
            .aspectRatio(2 / 3, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            Text(item.title).font(.caption).lineLimit(2).foregroundStyle(Theme.text)
            if let y = item.year { Text(y).font(.caption2).foregroundStyle(Theme.sub) }
        }
        .contentShape(Rectangle())
    }
}
