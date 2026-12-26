import SwiftUI

/**
 * Full-screen playback.
 * Live: Up and Down change channel, Select shows the info bar, Select again opens the menu.
 * Movies and episodes: Left and Right skip back 10 s / forward 30 s, Play/Pause pauses.
 */
@MainActor struct PlayerScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    let request: PlayRequest

    @StateObject private var engine = VLCEngine()
    @State private var channel: Channel?
    @State private var showInfo = true
    @State private var showMenu = false
    @State private var toast: String?
    @State private var retries = 0
    /** Live TV stopped because the app went out of sight; started again when it comes back. */
    @State private var stoppedInBackground = false
    @State private var hideTask: Task<Void, Never>?
    @State private var toastTask: Task<Void, Never>?
    @FocusState private var videoFocused: Bool

    init(request: PlayRequest) {
        self.request = request
        _channel = State(initialValue: request.channel)
    }

    private var isLive: Bool { request.kind == .live }
    private var address: String { channel.map { model.playURL($0) } ?? request.url }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            PlayerSurface(engine: engine).ignoresSafeArea()

            Button { selectPressed() } label: { Color.clear.contentShape(Rectangle()) }
                .buttonStyle(BareButtonStyle())
                .focused($videoFocused)
                .ignoresSafeArea()
                .onMoveCommand(perform: move)
                .onPlayPauseCommand { engine.togglePause(); flashInfo() }
                .onExitCommand { close() }

            if engine.buffering && !engine.failed {
                ProgressView().scaleEffect(1.6).tint(Theme.accent)
            }
            if engine.failed {
                VStack(spacing: 12) {
                    Text(isLive ? "This channel is not responding." : "This video could not be played.").font(.title3)
                    Text("Press Select to try again, Menu to go back.").foregroundStyle(Theme.sub)
                }
                .padding(40).background(Theme.panel.opacity(0.92), in: RoundedRectangle(cornerRadius: 24))
            }
            if showInfo || !engine.isPlaying && !engine.buffering && !engine.failed {
                VStack { Spacer(); infoBar }.ignoresSafeArea(edges: .bottom).allowsHitTesting(false)
            }
            if let toast {
                VStack {
                    Text(toast).font(.headline).padding(.horizontal, 28).padding(.vertical, 14)
                        .background(Theme.panel.opacity(0.95), in: Capsule())
                    Spacer()
                }.padding(.top, 60).allowsHitTesting(false)
            }
        }
        .confirmationDialog(menuTitle, isPresented: $showMenu, titleVisibility: .visible) { menuButtons }
        .onAppear {
            videoFocused = true
            KeepAwake.shared.begin()
            start(request.url, at: request.startSeconds)
        }
        .onDisappear { KeepAwake.shared.end(); savePosition(); engine.stop() }
        .onChange(of: phase) { _, now in phaseChanged(now) }
        .onChange(of: engine.seconds) { _, s in tick(s) }
        .onChange(of: engine.failed) { _, failed in
            // Live streams drop now and then: try twice before showing the error.
            if failed, isLive, retries < 2 {
                retries += 1
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { start(address, at: 0) }
            }
        }
        .onChange(of: engine.ended) { _, ended in
            guard ended else { return }
            if !isLive { close() } else if retries < 2 { retries += 1; start(address, at: 0) }
        }
        .onChange(of: engine.isPlaying) { _, playing in if playing { flashInfo() } }
    }

    // MARK: - Actions

    private func start(_ url: String, at seconds: Double) {
        engine.open(url, startSeconds: seconds, settings: model.settings, subtitles: model.settings.subtitlesOn || engine.subtitlesWanted)
    }

    private func selectPressed() {
        if engine.failed { retries = 0; start(address, at: isLive ? 0 : Double(engine.seconds)); return }
        if showInfo { showMenu = true } else { flashInfo() }
    }

    private func move(_ d: MoveCommandDirection) {
        if isLive {
            switch d {
            case .up: zap(-1)
            case .down: zap(1)
            default: flashInfo()
            }
        } else {
            switch d {
            case .left: engine.jump(-10); flashInfo()
            case .right: engine.jump(30); flashInfo()
            default: flashInfo()
            }
        }
    }

    private func zap(_ step: Int) {
        let list = request.zapList
        guard list.count > 1, let current = channel, let at = list.firstIndex(where: { $0.id == current.id }) else { return }
        let next = list[(at + step + list.count) % list.count]
        channel = next
        retries = 0
        model.noteWatched(next)
        start(model.playURL(next), at: 0)
        flashInfo()
    }

    private func flashInfo() {
        showInfo = true
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            if !Task.isCancelled { showInfo = false }
        }
    }

    private func say(_ text: String) {
        toast = text
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            if !Task.isCancelled { toast = nil }
        }
    }

    /** Saves the place in a film and lets go of the stream when the app is put away; live TV starts again on return. */
    private func phaseChanged(_ now: ScenePhase) {
        #if !os(macOS)
        if now == .background {
            savePosition()
            if isLive { stoppedInBackground = true; engine.stop() } else { engine.pause() }
        } else if now == .active, stoppedInBackground {
            stoppedInBackground = false
            // The group may have been locked again meanwhile.
            if let ch = channel, model.isLocked(ch.groupId) { close() } else { start(address, at: 0) }
        }
        #endif
    }

    /** Also saved every 20 seconds, in case the app is closed without warning. */
    private func tick(_ s: Int) {
        if s > 0, s % 20 == 0 { savePosition() }
        if isLive, s == 30 { retries = 0 }
    }

    private func savePosition() {
        guard let key = request.resumeKey, engine.seconds > 0 else { return }
        model.savePosition(key, seconds: Double(engine.seconds), duration: Double(engine.lengthSeconds))
    }

    private func close() {
        savePosition()
        engine.stop()
        model.nowPlaying = nil
    }

    // MARK: - Menu

    private var menuTitle: String { channel?.name ?? request.title }

    @ViewBuilder private var menuButtons: some View {
        Button(engine.subtitlesWanted ? "Subtitles: turn off" : "Subtitles: turn on") {
            let on = !engine.subtitlesWanted
            say(engine.setSubtitles(on) ? (on ? "Subtitles on" : "Subtitles off") : "This stream has no subtitles")
        }
        Button("Next subtitle track") { say(engine.nextSubtitle()) }
        Button("Next audio track") { say(engine.nextAudio()) }
        if let ch = channel {
            Button(model.isFavourite(ch) ? "Remove from favourites" : "Add to favourites") {
                model.toggleFavourite(ch)
                say(model.isFavourite(ch) ? "Added to favourites" : "Removed from favourites")
            }
        }
        if let ch = channel, model.settings.multiView {
            Button("Multi-view with this channel") { engine.stop(); model.playMulti([ch]) }
        }
        if !isLive {
            Button("Start over") { engine.seek(toSeconds: 0) }
        }
        Button("Close player") { close() }
        Button("Cancel", role: .cancel) {}
    }

    // MARK: - Info bar

    @ViewBuilder private var infoBar: some View {
        let _ = model.guideVersion
        VStack(alignment: .leading, spacing: 10) {
            if let ch = channel {
                HStack(spacing: 18) {
                    Logo(url: ch.logo, size: 70)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(ch.number)  \(ch.name)").font(.title3).bold().lineLimit(1)
                        if let p = model.guide.now(ch, at: model.now) {
                            Text("\(Fmt.span(p))   \(p.title)").foregroundStyle(Theme.text).lineLimit(1)
                            ProgressView(value: p.progress(at: Date())).tint(Theme.accent).frame(maxWidth: 700)
                        } else {
                            Text("No guide for this channel").foregroundStyle(Theme.sub)
                        }
                        if let n = model.guide.next(ch, at: model.now) {
                            Text("Next  \(Fmt.time(n.start))   \(n.title)").foregroundStyle(Theme.sub).lineLimit(1)
                        }
                    }
                    Spacer()
                }
                Text("▲▼ change channel   ·   Select: menu   ·   Menu: back").font(.caption).foregroundStyle(Theme.sub)
            } else {
                Text(request.title).font(.title3).bold().lineLimit(1)
                if let s = request.subtitle { Text(s).foregroundStyle(Theme.sub).lineLimit(1) }
                if engine.lengthSeconds > 0 {
                    HStack(spacing: 16) {
                        Text(clock(engine.seconds)).monospacedDigit()
                        ProgressView(value: Double(engine.seconds), total: Double(max(1, engine.lengthSeconds))).tint(Theme.accent)
                        Text(clock(engine.lengthSeconds)).monospacedDigit()
                    }
                }
                Text((engine.isPlaying ? "" : "Paused   ·   ") + "◀ 10 s   ▶ 30 s   ·   Select: menu   ·   Menu: back")
                    .font(.caption).foregroundStyle(Theme.sub)
            }
        }
        .padding(.horizontal, 80).padding(.top, 40).padding(.bottom, 60)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .top, endPoint: .bottom))
    }

    private func clock(_ s: Int) -> String {
        s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
}
