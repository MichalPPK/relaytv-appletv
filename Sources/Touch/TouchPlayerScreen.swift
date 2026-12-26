import SwiftUI

/**
 * Full-screen playback on iPhone, iPad and Mac.
 * Touch: tap shows or hides the controls; double-tap the left or right side skips back 10 s / forward 30 s;
 * on live TV swipe up or down to change channel.
 * Keyboard: Space play/pause, ← → skip (live: info), ↑ ↓ change channel, S subtitles, A audio, F favourite, I info, Esc close.
 */
@MainActor struct TouchPlayerScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    let request: PlayRequest

    @StateObject private var engine = VLCEngine()
    @State private var channel: Channel?
    @State private var controls = true
    @State private var hideTask: Task<Void, Never>?
    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?
    @State private var retries = 0
    /** Live TV stopped because the app went out of sight; started again when it comes back. */
    @State private var stoppedInBackground = false
    @State private var scrubbing = false
    @State private var scrubValue = 0.0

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
            touchLayer
            if engine.buffering && !engine.failed { ProgressView().controlSize(.large).tint(.white) }
            if engine.failed { failedNote }
            if controls { controlsLayer.transition(.opacity) }
            if let toast {
                VStack {
                    Text(toast).font(.headline).padding(.horizontal, 20).padding(.vertical, 10).background(.ultraThinMaterial, in: Capsule())
                    Spacer()
                }
                .padding(.top, 70).allowsHitTesting(false)
            }
            keyboardShortcuts
        }
        #if os(iOS)
        .statusBarHidden(!controls)
        .persistentSystemOverlays(.hidden)
        #endif
        #if os(macOS)
        .onContinuousHover { if case .active = $0 { showControls() } }
        #endif
        .onChange(of: phase) { _, now in phaseChanged(now) }
        .animation(.easeOut(duration: 0.2), value: controls)
        .onAppear {
            KeepAwake.shared.begin()
            start(request.url, at: request.startSeconds)
            showControls()
        }
        .onDisappear {
            KeepAwake.shared.end()
            savePosition()
            engine.stop()
        }
        .onChange(of: engine.failed) { _, failed in
            if failed, isLive, retries < 2 {
                retries += 1
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { start(address, at: 0) }
            }
        }
        .onChange(of: engine.ended) { _, ended in
            guard ended else { return }
            if !isLive { close() } else if retries < 2 { retries += 1; start(address, at: 0) }
        }
        .onChange(of: engine.seconds) { _, s in
            if !scrubbing { scrubValue = Double(s) }
            tick(s)
        }
    }

    // MARK: - Touch

    private var touchLayer: some View {
        GeometryReader { geo in
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(count: 2, coordinateSpace: .local) { point in
                    #if os(macOS)
                    NSApp.keyWindow?.toggleFullScreen(nil)
                    #else
                    guard !isLive else { return }
                    skip(point.x < geo.size.width / 2 ? -10 : 30)
                    #endif
                }
                .onTapGesture { if controls { hideControls() } else { showControls() } }
                .gesture(DragGesture(minimumDistance: 50).onEnded { v in
                    guard isLive, abs(v.translation.height) > abs(v.translation.width) * 1.5 else { return }
                    zap(v.translation.height < 0 ? 1 : -1)
                })
        }
        .ignoresSafeArea()
    }

    private var controlsLayer: some View {
        VStack(spacing: 0) {
            topBar
            Spacer()
            centerButtons
            Spacer()
            bottomBar
        }
        .buttonStyle(.plain)
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .background(
            LinearGradient(colors: [.black.opacity(0.7), .clear, .clear, .black.opacity(0.8)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea().allowsHitTesting(false)
        )
    }

    private var topBar: some View {
        HStack(spacing: Device.isPhone ? 6 : 18) {
            Button { close() } label: { Image(systemName: "xmark").font(.title2.weight(.semibold)).frame(width: 44, height: 44) }
                .accessibilityLabel("Close")
            VStack(alignment: .leading, spacing: 2) {
                Text(channel.map { "\($0.number)  \($0.name)" } ?? request.title).font(.headline).lineLimit(1)
                if let s = request.subtitle, channel == nil { Text(s).font(.subheadline).foregroundStyle(.white.opacity(0.7)).lineLimit(1) }
            }
            Spacer()
            subtitleMenu
            audioMenu
            if let ch = channel, model.settings.multiView {
                Button { engine.stop(); model.playMulti([ch]) } label: {
                    Image(systemName: "rectangle.split.2x2").font(.title2).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Multi-view")
            }
            if let ch = channel {
                Button { toggleFavourite(ch) } label: {
                    Image(systemName: model.isFavourite(ch) ? "star.fill" : "star").font(.title2).frame(width: 44, height: 44)
                }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, Device.isPhone ? 12 : 24).padding(.top, 12)
    }

    private var subtitleMenu: some View {
        let _ = engine.tracksChanged
        let tracks = engine.subtitleTracks
        return Menu {
            Button { engine.selectSubtitle(-1); keepControls() } label: { pickLabel("Off", engine.currentSubtitle < 0) }
            ForEach(Array(tracks.enumerated()), id: \.offset) { _, t in
                Button { engine.selectSubtitle(t.0); keepControls() } label: { pickLabel(t.1, engine.currentSubtitle == t.0) }
            }
            if tracks.isEmpty { Text("This stream has no subtitles") }
        } label: {
            Image(systemName: engine.currentSubtitle >= 0 ? "captions.bubble.fill" : "captions.bubble").font(.title2).frame(width: 44, height: 44)
        }
    }

    private var audioMenu: some View {
        let _ = engine.tracksChanged
        let tracks = engine.audioTracks
        return Menu {
            ForEach(Array(tracks.enumerated()), id: \.offset) { _, t in
                Button { engine.selectAudio(t.0); keepControls() } label: { pickLabel(t.1, engine.currentAudio == t.0) }
            }
            if tracks.isEmpty { Text("No audio tracks found yet") }
        } label: {
            Image(systemName: "speaker.wave.2").font(.title2).frame(width: 44, height: 44)
        }
    }

    @ViewBuilder private func pickLabel(_ title: String, _ on: Bool) -> some View {
        if on { Label(title, systemImage: "checkmark") } else { Text(title) }
    }

    private var centerButtons: some View {
        HStack(spacing: Device.isPhone ? 40 : 70) {
            if isLive {
                roundButton("chevron.up", size: 30) { zap(-1) }
            } else {
                roundButton("gobackward.10", size: 34) { skip(-10) }
            }
            roundButton(engine.isPlaying ? "pause.fill" : "play.fill", size: 44) { engine.togglePause(); showControls() }
            if isLive {
                roundButton("chevron.down", size: 30) { zap(1) }
            } else {
                roundButton("goforward.30", size: 34) { skip(30) }
            }
        }
        .foregroundStyle(.white)
    }

    private func roundButton(_ icon: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: size, weight: .semibold))
                .frame(width: size * 2.1, height: size * 2.1)
                .background(.ultraThinMaterial, in: Circle())
        }
    }

    @ViewBuilder private var bottomBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let ch = channel {
                let _ = model.guideVersion
                if let p = model.guide.now(ch, at: model.now) {
                    Text("\(Fmt.span(p))   \(p.title)").font(.subheadline).lineLimit(1)
                    ProgressView(value: p.progress(at: Date())).tint(Theme.accent)
                    if let d = p.desc, !d.isEmpty { Text(d).font(.caption).foregroundStyle(.white.opacity(0.7)).lineLimit(2) }
                } else {
                    Text("No guide for this channel").font(.subheadline).foregroundStyle(.white.opacity(0.7))
                }
                if let n = model.guide.next(ch, at: model.now) {
                    Text("Next  \(Fmt.time(n.start))   \(n.title)").font(.caption).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                }
            } else if engine.lengthSeconds > 0 {
                Slider(value: $scrubValue, in: 0...Double(max(1, engine.lengthSeconds))) { editing in
                    scrubbing = editing
                    if editing { hideTask?.cancel() } else { engine.seek(toSeconds: Int(scrubValue)); showControls() }
                }
                .tint(Theme.accent)
                HStack {
                    Text(clock(Int(scrubValue))).monospacedDigit()
                    Spacer()
                    Text("-" + clock(max(0, engine.lengthSeconds - Int(scrubValue)))).monospacedDigit()
                }
                .font(.caption).foregroundStyle(.white.opacity(0.8))
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 28).padding(.bottom, 24)
    }

    private var failedNote: some View {
        VStack(spacing: 14) {
            Text(isLive ? "This channel is not responding." : "This video could not be played.").font(.headline)
            HStack(spacing: 20) {
                Button("Try again") { retries = 0; start(address, at: isLive ? 0 : Double(engine.seconds)) }
                    .buttonStyle(.borderedProminent)
                Button("Close") { close() }.buttonStyle(.bordered)
            }
        }
        .padding(28)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
    }

    // MARK: - Keyboard

    /** Invisible buttons carrying the hardware keyboard shortcuts. */
    private var keyboardShortcuts: some View {
        ZStack {
            Button("Play or pause") { engine.togglePause(); showControls() }.keyboardShortcut(.space, modifiers: [])
            Button("Back") { if isLive { showControls() } else { skip(-10) } }.keyboardShortcut(.leftArrow, modifiers: [])
            Button("Forward") { if isLive { showControls() } else { skip(30) } }.keyboardShortcut(.rightArrow, modifiers: [])
            Button("Previous channel") { zap(-1) }.keyboardShortcut(.upArrow, modifiers: [])
            Button("Next channel") { zap(1) }.keyboardShortcut(.downArrow, modifiers: [])
            Button("Subtitles") {
                let on = !engine.subtitlesWanted
                say(engine.setSubtitles(on) ? (on ? "Subtitles on" : "Subtitles off") : "This stream has no subtitles")
            }.keyboardShortcut("s", modifiers: [])
            Button("Audio") { say(engine.nextAudio()) }.keyboardShortcut("a", modifiers: [])
            Button("Favourite") { if let ch = channel { toggleFavourite(ch) } }.keyboardShortcut("f", modifiers: [])
            Button("Info") { if controls { hideControls() } else { showControls() } }.keyboardShortcut("i", modifiers: [])
            Button("Close") { close() }.keyboardShortcut(.escape, modifiers: [])
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .accessibilityHidden(true)
    }

    // MARK: - Actions

    private func start(_ url: String, at seconds: Double) {
        engine.open(url, startSeconds: seconds, settings: model.settings, subtitles: model.settings.subtitlesOn || engine.subtitlesWanted)
    }

    private func skip(_ s: Int) {
        guard !isLive else { return }
        engine.jump(s)
        say(s < 0 ? "−\(-s) s" : "+\(s) s")
        showControls()
    }

    private func zap(_ step: Int) {
        guard isLive else { return }
        let list = request.zapList
        guard list.count > 1, let current = channel, let at = list.firstIndex(where: { $0.id == current.id }) else { return }
        let next = list[(at + step + list.count) % list.count]
        channel = next
        retries = 0
        model.noteWatched(next)
        start(model.playURL(next), at: 0)
        showControls()
    }

    private func toggleFavourite(_ ch: Channel) {
        model.toggleFavourite(ch)
        say(model.isFavourite(ch) ? "Added to favourites" : "Removed from favourites")
    }

    private func showControls() {
        controls = true
        keepControls()
    }

    /** Keeps the controls up for another 4 seconds (not while dragging the time bar). */
    private func keepControls() {
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if !Task.isCancelled, !scrubbing, engine.isPlaying { controls = false }
        }
    }

    private func hideControls() {
        hideTask?.cancel()
        controls = false
    }

    private func say(_ text: String) {
        toast = text
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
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

    private func clock(_ s: Int) -> String {
        s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
}
