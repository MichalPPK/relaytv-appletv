import SwiftUI

/** Movies or shows on iPhone, iPad and Mac: categories beside (or above, in narrow windows) a grid of posters. Tap a poster for details. */
@MainActor struct TouchVodView: View {
    @Environment(AppModel.self) private var model
    @IsWide private var wide
    let shows: Bool
    @State private var opened: VodItem?
    @State private var filter = ""
    @State private var pickingCategory = false

    private var browser: VodBrowser { shows ? model.shows : model.movies }
    private var current: Source? { model.vodSources.first { $0.id == browser.sourceId } ?? model.vodSources.first }

    var body: some View {
        Group {
            if model.vodSources.isEmpty {
                EmptyNote(title: shows ? "No shows" : "No movies",
                          detail: "Movies and shows come from Xtream logins. Channels from M3U playlists are all under Live TV.")
            } else if wide {
                HStack(spacing: 0) {
                    categories.frame(width: 280)
                    Divider()
                    content
                }
            } else {
                VStack(spacing: 0) {
                    Button { pickingCategory = true } label: {
                        Label(title, systemImage: "chevron.up.chevron.down").font(.subheadline.weight(.semibold)).lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 18).padding(.vertical, 8)
                    }
                    content
                }
            }
        }
        .navigationTitle(title)
        .inlineTitle()
        .background(Theme.background)
        .filterBox($filter, prompt: shows ? "Filter shows" : "Filter movies")
        .task(id: "\(current?.id ?? "-")|\(browser.generation)") {
            if let s = current { await browser.open(s) }
        }
        .sheet(isPresented: $pickingCategory) {
            NavigationStack {
                categories.navigationTitle("Categories").inlineTitle().closeButton { pickingCategory = false }
            }
            .environment(model)
        }
        .sheet(item: $opened) { item in
            Group {
                if shows { ShowDetailView(show: item) } else { MovieDetailView(movie: item) }
            }
            .environment(model)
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
        ThemedList {
            if model.vodSources.count > 1 {
                Section("Login") {
                    ForEach(model.vodSources) { s in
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
                case .loading: ProgressView()
                case .failed(let why): Text(why).foregroundStyle(Theme.sub)
                default: ForEach(browser.categories) { c in pickRow(.category(c.id), c.name, nil) }
                }
            }
        }
        .rowButtons()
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
            default: grid(model.settings.sortAtoZ ? browser.itemsAZ : browser.items, empty: "Nothing in this category.")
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
                LazyVGrid(columns: [GridItem(.adaptive(minimum: Device.isPhone ? 104 : 140, maximum: 180), spacing: Device.isPhone ? 12 : 18)], spacing: 22) {
                    ForEach(shown) { item in
                        Button { opened = item } label: { PosterTile(item: item) }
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

struct PosterTile: View {
    let item: VodItem

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // The colour sets the size; the picture only fills it, so an oddly shaped poster cannot stretch the grid.
            Theme.panel2
                .aspectRatio(2 / 3, contentMode: .fit)
                .overlay { Art(address: item.poster) { Text(item.title).font(.caption).multilineTextAlignment(.center).padding(8) } }
                .clipShape(RoundedRectangle(cornerRadius: 10))
            Text(item.title).font(.caption).lineLimit(2).foregroundStyle(Theme.text)
            if let y = item.year { Text(y).font(.caption2).foregroundStyle(Theme.sub) }
        }
        .contentShape(Rectangle())
    }
}
