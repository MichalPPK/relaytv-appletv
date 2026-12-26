import SwiftUI

/** Poster beside the text, or above it on iPhone. */
@MainActor private struct DetailLayout<Poster: View, Info: View>: View {
    @IsWide private var wide
    @ViewBuilder let poster: Poster
    @ViewBuilder let info: Info

    var body: some View {
        Group {
            if wide {
                HStack(alignment: .top, spacing: Metrics.gap) {
                    poster
                    ScrollView { info.frame(maxWidth: .infinity, alignment: .leading) }
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        poster.frame(maxWidth: .infinity)
                        info
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(Metrics.sheetPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.background)
    }
}

@MainActor private struct PosterArt: View {
    let item: VodItem
    let size: CGSize

    var body: some View {
        ZStack {
            Theme.panel2
            Art(address: item.poster) { Text(item.title).font(.caption).multilineTextAlignment(.center).padding(8) }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

@MainActor struct MovieDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let movie: VodItem
    @State private var detail: VodDetail?

    var body: some View {
        NavigationStack {
            DetailLayout {
                PosterArt(item: movie, size: Metrics.detailPoster)
            } info: {
                VStack(alignment: .leading, spacing: Device.isTV ? 22 : 14) {
                    Text(movie.title).font(.title2).bold()
                    Text([movie.year, movie.rating.map { "★ \($0)" }, detail?.duration, detail?.genre].compactMap { $0 }.joined(separator: "  ·  "))
                        .foregroundStyle(Theme.sub)
                    ButtonRow {
                        if let r = model.resumePoint(movie.key) {
                            Button("Resume from \(Int(r.seconds) / 60) min") { play(fromStart: false) }.mainButton()
                            Button("From the start") { play(fromStart: true) }.sideButton()
                        } else {
                            Button("Play") { play(fromStart: true) }.mainButton()
                        }
                        Button(model.isFavourite(movie) ? "Remove favourite" : "Favourite") { model.toggleFavourite(movie) }.sideButton()
                    }
                    if let plot = detail?.plot { Text(plot).foregroundStyle(Theme.text) } else if detail == nil { ProgressView() }
                    if let d = detail?.director { Text("Director: \(d)").font(.caption).foregroundStyle(Theme.sub) }
                    if let c = detail?.cast { Text("Cast: \(c)").font(.caption).foregroundStyle(Theme.sub).lineLimit(3) }
                }
            }
            .closeButton { dismiss() }
        }
        .sheetSize()
        .task {
            guard let s = model.source(movie.sourceId) else { detail = VodDetail(); return }
            detail = (try? await XtreamClient(s).movieDetail(movie.id)) ?? VodDetail()
        }
    }

    private func play(fromStart: Bool) {
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { model.playMovie(movie, fromStart: fromStart) }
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
        NavigationStack {
            DetailLayout {
                PosterArt(item: show, size: Metrics.showPoster)
            } info: {
                VStack(alignment: .leading, spacing: Device.isTV ? 20 : 12) {
                    Text(show.title).font(.title2).bold()
                    if let plot = detail?.info.plot { Text(plot).font(.callout).foregroundStyle(Theme.sub).lineLimit(5) }
                    Button(model.isFavourite(show) ? "Remove favourite" : "Favourite") { model.toggleFavourite(show) }.sideButton()
                    episodes
                }
            }
            .closeButton { dismiss() }
        }
        .sheetSize()
        .task {
            guard let s = model.source(show.sourceId) else { failed = "This login was removed."; return }
            do {
                let d = try await XtreamClient(s).showDetail(show.id)
                detail = d
                season = d.episodes.first?.season ?? 1
            } catch { failed = describe(error) }
        }
    }

    @ViewBuilder private var episodes: some View {
        if let failed {
            Text("Could not load the episodes. \(failed)").foregroundStyle(.orange)
        } else if let d = detail {
            let seasons = Array(Set(d.episodes.map(\.season))).sorted()
            if seasons.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Device.isTV ? 20 : 8) {
                        ForEach(seasons, id: \.self) { s in
                            Button("Season \(s)") { season = s }.sideButton()
                                .foregroundStyle(s == season ? Theme.accent : Theme.text)
                        }
                    }
                    .padding(.vertical, Device.isTV ? 20 : 2)
                }
                .tvFocusSection()
            }
            if d.episodes.isEmpty { Text("No episodes listed.").foregroundStyle(Theme.sub) }
            LazyVStack(spacing: Device.isTV ? 16 : 8) {
                ForEach(d.episodes.filter { $0.season == season }) { e in episodeRow(e) }
            }
            .tvFocusSection()
        } else {
            ProgressView()
        }
    }

    private func episodeRow(_ e: Episode) -> some View {
        Button { play(e) } label: {
            HStack(spacing: Device.isTV ? 20 : 12) {
                Text("E\(e.number)").monospacedDigit().opacity(0.7).frame(width: Device.isTV ? 90 : 38, alignment: .leading)
                Text(e.title).lineLimit(2).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if let r = model.resumePoint("\(show.sourceId)|ep|\(e.id)") {
                    Text("\(Int(r.seconds) / 60) min watched").font(.caption).opacity(0.8)
                }
            }
            #if !os(tvOS)
            .padding(12)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
            #endif
        }
        #if !os(tvOS)
        .buttonStyle(.plain)
        #endif
    }

    private func play(_ e: Episode) {
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { model.playEpisode(e, show: show) }
    }
}

extension View {
    /** The main action of a sheet: filled on touch screens and the Mac, the system look on Apple TV. */
    @ViewBuilder func mainButton() -> some View {
        #if os(tvOS)
        self
        #else
        self.buttonStyle(.borderedProminent).controlSize(.large)
        #endif
    }

    @ViewBuilder func sideButton() -> some View {
        #if os(tvOS)
        self
        #else
        self.buttonStyle(.bordered).controlSize(.large)
        #endif
    }
}
