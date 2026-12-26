import SwiftUI

/** Everything the root view of each app needs: saving, the theme, the PIN sheet and what happens in the background. */
@MainActor struct AppPlumbing: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(TipJar.self) private var jar
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        @Bindable var m = model
        content
            .sheet(item: $m.pinPrompt) { p in PinSheet(prompt: p).environment(model) }
            .modifier(SaveOnChange())
            .onChange(of: model.settings.theme) { _, _ in applyTheme() }
            .onChange(of: model.settings.accent) { _, _ in applyTheme() }
            .onChange(of: phase) { _, now in
                #if !os(macOS)
                if now == .background { model.relock() }
                #endif
            }
            .task { jar.listen() }
            .tint(Theme.accent)
            .preferredColorScheme(.dark)
    }

    private func applyTheme() { ThemeStore.shared.set(theme: model.settings.theme, accent: model.settings.accent) }
}

extension View {
    /**
     * Shows [content] over everything while something plays. The Mac has no full-screen cover, so there it is a layer over
     * the window. The id makes going from multi-view to one channel start a fresh player.
     */
    @ViewBuilder func playerCover<P: View>(_ model: AppModel, @ViewBuilder content: @escaping (PlayRequest) -> P) -> some View {
        let shown = Binding(get: { model.nowPlaying != nil }, set: { if !$0 { model.nowPlaying = nil } })
        #if os(macOS)
        self
            .disabled(shown.wrappedValue)
            .toolbar(shown.wrappedValue ? .hidden : .automatic, for: .windowToolbar)
            .overlay { if let r = model.nowPlaying { content(r).id(r.id) } }
        #else
        self.fullScreenCover(isPresented: shown) {
            if let r = model.nowPlaying { content(r).id(r.id).environment(model) }
        }
        #endif
    }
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
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(spacing: Device.isTV ? 30 : 20) {
                RelayLogo(size: Device.isTV ? 140 : 96)
                Text("Welcome to PRX RelayTV").font(.largeTitle).bold().multilineTextAlignment(.center)
                Text("Add the playlist from your TV provider to start. You can add several, and extra TV guides, in Settings later.")
                    .foregroundStyle(Theme.sub).multilineTextAlignment(.center).frame(maxWidth: Device.isTV ? 1000 : 520)
                ButtonRow {
                    NavigationLink("Add an Xtream login") { SourceEditor(source: Source(name: "My TV", kind: .xtream), isNew: true) }
                    NavigationLink("Add an M3U playlist") { SourceEditor(source: Source(name: "My playlist", kind: .m3u), isNew: true) }
                }
                #if !os(tvOS)
                .buttonStyle(.borderedProminent).controlSize(.large)
                #endif
                Button("Look around with the demo") { model.addDemo() }
                    #if !os(tvOS)
                    .buttonStyle(.bordered)
                    #endif
                Text("PRX RelayTV is a player. It comes with no channels, films or subscriptions.")
                    .font(.caption).foregroundStyle(Theme.sub).multilineTextAlignment(.center)
            }
            .padding(Metrics.sheetPadding)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center)
        .background(Theme.background)
    }
}
