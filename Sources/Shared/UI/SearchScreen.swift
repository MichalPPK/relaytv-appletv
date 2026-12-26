import SwiftUI

/** Searches channel names, and movie and show titles of every Xtream login. */
@MainActor struct SearchScreen: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var channels: [Channel] = []
    @State private var movies: [VodItem] = []
    @State private var shows: [VodItem] = []
    @State private var searching = false
    @State private var opened: VodItem?

    var body: some View {
        NavigationStack {
            ThemedList {
                if query.trimmingCharacters(in: .whitespaces).count < 2 {
                    Text("Type at least two letters.").foregroundStyle(Theme.sub)
                } else {
                    if searching { ProgressView() }
                    if !channels.isEmpty {
                        Section("Channels") {
                            ForEach(channels) { ch in
                                Button { model.play(ch, from: channels) } label: { ChannelRow(channel: ch) }
                            }
                        }
                    }
                    if !movies.isEmpty { Section("Movies") { ForEach(movies) { m in vodRow(m) } } }
                    if !shows.isEmpty { Section("Shows") { ForEach(shows) { s in vodRow(s) } } }
                    if !searching && channels.isEmpty && movies.isEmpty && shows.isEmpty {
                        Text("Nothing found.").foregroundStyle(Theme.sub)
                    }
                }
            }
            .rowButtons()
            .searchable(text: $query, prompt: "Channels, movies, shows")
            .navigationTitle("Search")
            .inlineTitle()
        }
        .task(id: query) { await run() }
        .sheet(item: $opened) { item in
            Group {
                if item.streamURL.isEmpty { ShowDetailView(show: item) } else { MovieDetailView(movie: item) }
            }
            .environment(model)
        }
    }

    private func vodRow(_ v: VodItem) -> some View {
        Button { opened = v } label: {
            HStack {
                Text(v.title).lineLimit(1)
                Spacer()
                if let y = v.year { Text(y).foregroundStyle(Theme.sub) }
                if model.vodSources.count > 1, let s = model.source(v.sourceId) { Text(s.name).font(.caption).foregroundStyle(Theme.sub) }
            }
        }
    }

    private func run() async {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard q.count >= 2 else { channels = []; movies = []; shows = []; return }
        try? await Task.sleep(nanoseconds: 400_000_000) // wait for typing to pause
        if Task.isCancelled { return }
        searching = true
        defer { searching = false }
        func hit(_ t: String) -> Bool { t.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        let hidden = model.settings.hideLocked && !model.unlocked && !model.pin.isEmpty
        channels = Array(model.channels(.all).filter { !(hidden && model.lockedGroups.contains($0.groupId)) && hit($0.name) }.prefix(80))
        var m: [VodItem] = [], s: [VodItem] = []
        for src in model.vodSources {
            m += await model.movies.all(src).filter { hit($0.title) }
            s += await model.shows.all(src).filter { hit($0.title) }
            if Task.isCancelled { return }
        }
        movies = Array(m.prefix(80))
        shows = Array(s.prefix(80))
    }
}
