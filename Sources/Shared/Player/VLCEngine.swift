import SwiftUI
#if os(tvOS)
import TVVLCKit
#elseif os(macOS)
import VLCKit
#else
import MobileVLCKit
#endif

/** One VLC player and what the screen needs to know about it. */
final class VLCEngine: NSObject, ObservableObject, VLCMediaPlayerDelegate {
    let player = VLCMediaPlayer()

    @Published private(set) var buffering = true
    @Published private(set) var isPlaying = false
    @Published private(set) var failed = false
    @Published private(set) var ended = false
    /** Whole seconds, so the screen is not redrawn many times a second. */
    @Published private(set) var seconds = 0
    @Published private(set) var lengthSeconds = 0
    /** Goes up when VLC finds new audio or subtitle tracks, so track menus redraw. */
    @Published private(set) var tracksChanged = 0

    private(set) var subtitlesWanted = false
    private var subtitleLanguage = ""
    private var generation = 0

    override init() {
        super.init()
        player.delegate = self
    }

    func open(_ address: String, startSeconds: Double, settings: AppSettings, subtitles: Bool) {
        generation += 1
        failed = false; ended = false; buffering = true; seconds = 0; lengthSeconds = 0
        subtitlesWanted = subtitles
        subtitleLanguage = settings.subtitleLanguage.lowercased()
        guard let url = URL(string: address) else { failed = true; return }
        let media = VLCMedia(url: url)
        media.addOptions([
            "network-caching": settings.bufferMs,
            "http-user-agent": Http.userAgent,
            "http-reconnect": true,
        ])
        if startSeconds > 1 { media.addOption(":start-time=\(Int(startSeconds))") }
        if !settings.audioLanguage.isEmpty { media.addOption(":audio-language=\(settings.audioLanguage)") }
        if !settings.subtitleLanguage.isEmpty { media.addOption(":sub-language=\(settings.subtitleLanguage)") }
        player.media = media
        player.play()
        // Subtitle tracks are often found only after a few seconds; check again then.
        let g = generation
        for delay in [1.5, 4.0, 8.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, self.generation == g else { return }
                self.applySubtitleChoice()
            }
        }
    }

    func stop() {
        generation += 1
        player.stop()
    }

    /** Silences this player (multi-view plays the sound of one channel only). */
    var muted = false { didSet { applyMute() } }

    private func applyMute() {
        // VLC has no audio output until sound starts, so this is applied again when playback begins.
        if let audio = player.audio, audio.isMuted != muted { audio.isMuted = muted }
    }

    func pause() { if player.isPlaying { player.pause() } }

    func togglePause() {
        if player.isPlaying { player.pause() } else { player.play() }
    }

    func jump(_ delta: Int) {
        guard player.isSeekable else { return }
        if delta >= 0 { player.jumpForward(Int32(delta)) } else { player.jumpBackward(Int32(-delta)) }
    }

    func seek(toSeconds s: Int) {
        guard player.isSeekable else { return }
        player.time = VLCTime(int: Int32(max(0, s) * 1000))
    }

    // MARK: - Tracks

    /** (VLC index, name) of the subtitle tracks, "Disable" left out. */
    var subtitleTracks: [(Int32, String)] {
        let idx = (player.videoSubTitlesIndexes as? [NSNumber])?.map(\.int32Value) ?? []
        let names = (player.videoSubTitlesNames as? [String]) ?? []
        return zip(idx, names).filter { $0.0 >= 0 }.map { ($0.0, $0.1) }
    }

    var audioTracks: [(Int32, String)] {
        let idx = (player.audioTrackIndexes as? [NSNumber])?.map(\.int32Value) ?? []
        let names = (player.audioTrackNames as? [String]) ?? []
        return zip(idx, names).filter { $0.0 >= 0 }.map { ($0.0, $0.1) }
    }

    /**
     * Makes the shown subtitles match the choice. When subtitles are wanted and the stream has tracks but none is
     * picked, picks the preferred language, else the first, so they show without switching off and on again.
     */
    func applySubtitleChoice() {
        if !subtitlesWanted {
            if player.currentVideoSubTitleIndex >= 0 { player.currentVideoSubTitleIndex = -1 }
            return
        }
        let tracks = subtitleTracks
        guard !tracks.isEmpty, player.currentVideoSubTitleIndex < 0 else { return }
        let pick = tracks.first { !subtitleLanguage.isEmpty && $0.1.lowercased().contains(subtitleLanguage) } ?? tracks[0]
        player.currentVideoSubTitleIndex = pick.0
    }

    /** Turns subtitles on or off. Returns false when turning on but the stream has none. */
    @discardableResult
    func setSubtitles(_ on: Bool) -> Bool {
        subtitlesWanted = on
        applySubtitleChoice()
        return !on || !subtitleTracks.isEmpty
    }

    /** Next subtitle track, then Off. Returns what is on now. */
    func nextSubtitle() -> String {
        let tracks = subtitleTracks
        guard !tracks.isEmpty else { return "This stream has no subtitles" }
        let at = tracks.firstIndex { $0.0 == player.currentVideoSubTitleIndex }
        let next = (at ?? -1) + 1
        if next >= tracks.count {
            subtitlesWanted = false
            player.currentVideoSubTitleIndex = -1
            return "Subtitles off"
        }
        subtitlesWanted = true
        player.currentVideoSubTitleIndex = tracks[next].0
        return "Subtitles: \(tracks[next].1)"
    }

    var currentSubtitle: Int32 { player.currentVideoSubTitleIndex }
    var currentAudio: Int32 { player.currentAudioTrackIndex }

    /** A subtitle track by VLC index, or -1 for off. */
    func selectSubtitle(_ index: Int32) {
        subtitlesWanted = index >= 0
        player.currentVideoSubTitleIndex = index
    }

    func selectAudio(_ index: Int32) { player.currentAudioTrackIndex = index }

    func nextAudio() -> String {
        let tracks = audioTracks
        guard tracks.count > 1 else { return tracks.isEmpty ? "No audio tracks" : "Only one audio track" }
        let at = tracks.firstIndex { $0.0 == player.currentAudioTrackIndex } ?? 0
        let t = tracks[(at + 1) % tracks.count]
        player.currentAudioTrackIndex = t.0
        return "Audio: \(t.1)"
    }

    // MARK: - VLCMediaPlayerDelegate

    func mediaPlayerStateChanged(_ aNotification: Notification) {
        let state = player.state
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            switch state {
            case .opening, .buffering:
                if !self.player.isPlaying { self.buffering = true }
            case .playing:
                self.buffering = false; self.isPlaying = true
                self.applySubtitleChoice()
                self.applyMute()
                self.tracksChanged += 1
            case .paused:
                self.isPlaying = false
            case .error:
                self.failed = true; self.buffering = false; self.isPlaying = false
            case .ended:
                self.ended = true; self.isPlaying = false
            case .stopped:
                self.isPlaying = false
            case .esAdded:
                self.applySubtitleChoice()
                self.applyMute()
                self.tracksChanged += 1
            @unknown default:
                break
            }
        }
    }

    func mediaPlayerTimeChanged(_ aNotification: Notification) {
        let t = Int(player.time.intValue / 1000)
        let l = Int((player.media?.length.intValue ?? 0) / 1000)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if self.buffering { self.buffering = false }
            if !self.isPlaying, self.player.isPlaying { self.isPlaying = true; self.applyMute() }
            if self.seconds != t { self.seconds = t }
            if self.lengthSeconds != l { self.lengthSeconds = l }
        }
    }
}

/** The video picture. */
#if os(macOS)
struct PlayerSurface: NSViewRepresentable {
    let engine: VLCEngine

    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        v.wantsLayer = true
        v.layer?.backgroundColor = NSColor.black.cgColor
        engine.player.drawable = v
        return v
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
#else
struct PlayerSurface: UIViewRepresentable {
    let engine: VLCEngine

    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.backgroundColor = .black
        engine.player.drawable = v
        return v
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}
#endif
