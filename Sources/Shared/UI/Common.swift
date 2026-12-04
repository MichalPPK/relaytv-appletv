import SwiftUI

extension View {
    /** A focus section on Apple TV (helps the remote move between columns); nothing on iPad. */
    @ViewBuilder func tvFocusSection() -> some View {
        #if os(tvOS)
        self.focusSection()
        #else
        self
        #endif
    }
}

/** Sizes that differ between a TV across the room and an iPad in the hand. */
enum Metrics {
    #if os(tvOS)
    static let detailPoster = CGSize(width: 400, height: 600)
    static let showPoster = CGSize(width: 320, height: 480)
    static let sheetPadding: CGFloat = 80
    static let gap: CGFloat = 60
    #else
    static let detailPoster = CGSize(width: 220, height: 330)
    static let showPoster = CGSize(width: 200, height: 300)
    static let sheetPadding: CGFloat = 28
    static let gap: CGFloat = 28
    #endif
}

/** Saves everything kept between runs whenever any of it changes. */
@MainActor struct SaveOnChange: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        content
            .onChange(of: model.settings) { _, _ in model.persist() }
            .onChange(of: model.sources) { _, _ in model.persist() }
            .onChange(of: model.guides) { _, _ in model.persist() }
            .onChange(of: model.favourites) { _, _ in model.persist() }
            .onChange(of: model.recent) { _, _ in model.persist() }
            .modifier(SaveOnChange2())
    }
}

@MainActor struct SaveOnChange2: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        content
            .onChange(of: model.vodFavourites) { _, _ in model.persist() }
            .onChange(of: model.vodHistory) { _, _ in model.persist() }
            .onChange(of: model.resume) { _, _ in model.persist() }
            .onChange(of: model.lockedGroups) { _, _ in model.persist() }
            .onChange(of: model.pin) { _, _ in model.persist() }
    }
}

/** First start: no playlist yet. */
@MainActor struct WelcomeView: View {
    var body: some View {
        VStack(spacing: 30) {
            RelayLogo(size: 140)
            Text("Welcome to PRX RelayTV").font(.largeTitle).bold()
            Text("Add your IPTV playlist to start. You can add several, and extra TV guides, in Settings later.")
                .foregroundStyle(Theme.sub).multilineTextAlignment(.center).frame(maxWidth: 1000)
            HStack(spacing: 40) {
                NavigationLink("Add an Xtream login") { SourceEditor(source: Source(name: "My TV", kind: .xtream), isNew: true) }
                NavigationLink("Add an M3U playlist") { SourceEditor(source: Source(name: "My playlist", kind: .m3u), isNew: true) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
