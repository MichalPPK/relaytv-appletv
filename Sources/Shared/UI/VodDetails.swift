import SwiftUI

@MainActor struct MovieDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let movie: VodItem
    @State private var detail: VodDetail?

    var body: some View {
        let resume = model.resumePoint(movie.key)
        HStack(alignment: .top, spacing: Metrics.gap) {
            poster
            ScrollView { VStack(alignment: .leading, spacing: 22) {
                Text(movie.title).font(.title2).bold()
                Text([movie.year, movie.rating.map { "★ \($0)" }, detail?.duration, detail?.genre].compactMap { $0 }.joined(separator: "  ·  "))
                    .foregroundStyle(Theme.sub)
                if let plot = detail?.plot { Text(plot).lineLimit(8) } else if detail == nil { ProgressView() }
                if let d = detail?.director { Text("Director: \(d)").font(.caption).foregroundStyle(Theme.sub) }
                if let c = detail?.cast { Text("Cast: \(c)").font(.caption).foregroundStyle(Theme.sub).lineLimit(2) }
                HStack(spacing: 30) {
                    if let r = resume {
                        Button("Resume from \(Int(r.seconds) / 60) min") { play(fromStart: false) }
                        Button("From the start") { play(fromStart: true) }
                    } else {
                        Button("Play") { play(fromStart: true) }
                    }
                    Button(model.isFavourite(movie) ? "Remove favourite" : "Favourite") { model.toggleFavourite(movie) }
                }
                .padding(.top, 10)
            }.frame(maxWidth: .infinity, alignment: .leading) }
        }
        .padding(Metrics.sheetPadding)
        .task {
            guard let s = model.source(movie.sourceId) else { detail = VodDetail(); return }
            detail = (try? await XtreamClient(s).movieDetail(movie.id)) ?? VodDetail()
        }
    }

    private var poster: some View {
        ZStack {
            Theme.panel2
            if let p = movie.poster, let u = URL(string: p) { AsyncImage(url: u) { $0.resizable().scaledToFill() } placeholder: { Color.clear } }
        }
        .frame(width: Metrics.detailPoster.width, height: Metrics.detailPoster.height).clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func play(fromStart: Bool) {
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { model.playMovie(movie, fromStart: fromStart) }
    }
}

@MainActor struct ShowDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let show: VodItem
    @State private var detail: ShowDetail?
    @State private var failed: String?
    @State private var season = 1

    var body: some View {
        HStack(alignment: .top, spacing: Metrics.gap) {
            VStack(alignment: .leading, spacing: 20) {
                ZStack {
                    Theme.panel2
                    if let p = show.poster, let u = URL(string: p) { AsyncImage(url: u) { $0.resizable().scaledToFill() } placeholder: { Color.clear } }
                }
                .frame(width: Metrics.showPoster.width, height: Metrics.showPoster.height).clipShape(RoundedRectangle(cornerRadius: 16))
                Text(show.title).font(.title3).bold().frame(width: Metrics.showPoster.width, alignment: .leading)
                if let plot = detail?.info.plot { Text(plot).font(.caption).foregroundStyle(Theme.sub).lineLimit(8).frame(width: Metrics.showPoster.width, alignment: .leading) }
                Button(model.isFavourite(show) ? "Remove favourite" : "Favourite") { model.toggleFavourite(show) }
            }
            episodesColumn
        }
        .padding(Metrics.sheetPadding)
        .task {
            guard let s = model.source(show.sourceId) else { failed = "This login was removed."; return }
            do {
                let d = try await XtreamClient(s).showDetail(show.id)
                detail = d
                season = d.episodes.first?.season ?? 1
            } catch { failed = describe(error) }
        }
    }

    @ViewBuilder private var episodesColumn: some View {
        if let failed {
            EmptyNote(title: "Could not load the episodes", detail: failed)
        } else if let d = detail {
            let seasons = Array(Set(d.episodes.map(\.season))).sorted()
            VStack(alignment: .leading, spacing: 20) {
                if seasons.count > 1 {
                    ScrollView(.horizontal) {
                        HStack(spacing: 20) {
                            ForEach(seasons, id: \.self) { s in
                                Button("Season \(s)") { season = s }
                                    .foregroundStyle(s == season ? Theme.accent : Theme.text)
                            }
                        }
                        .padding(.vertical, 20)
                    }
                    .tvFocusSection()
                }
                if d.episodes.isEmpty {
                    EmptyNote(title: "No episodes listed")
                } else {
                    List(d.episodes.filter { $0.season == season }) { e in
                        Button { play(e) } label: {
                            HStack(spacing: 20) {
                                Text("E\(e.number)").monospacedDigit().foregroundStyle(Theme.sub).frame(width: 90, alignment: .leading)
                                Text(e.title).lineLimit(1)
                                Spacer()
                                if let r = model.resumePoint("\(show.sourceId)|ep|\(e.id)") {
                                    Text("\(Int(r.seconds) / 60) min watched").font(.caption).foregroundStyle(Theme.accent)
                                }
                            }
                        }
                    }
                }
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func play(_ e: Episode) {
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { model.playEpisode(e, show: show) }
    }
}
