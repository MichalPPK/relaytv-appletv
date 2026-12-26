import Foundation
import Observation

enum LoadState: Equatable {
    case idle, loading, ready
    case failed(String)
}

/** Which channels the Live list shows. */
enum GroupPick: Hashable {
    case favourites, recent, all
    case group(String)
}

/** What the full-screen player is asked to play. */
struct PlayRequest: Identifiable {
    enum Kind { case live, movie, episode, catchup, multi }
    let id = UUID()
    let kind: Kind
    let title: String
    let subtitle: String?
    let url: String
    /** Live: the channel and the list it came from, so Up and Down change channel. */
    let channel: Channel?
    let zapList: [Channel]
    /** Movies and episodes: where the watched position is kept. */
    let resumeKey: String?
    let startSeconds: Double
}

struct PinPrompt: Identifiable {
    let id = UUID()
    let reason: String
    let onSuccess: () -> Void
}

struct ResumePoint: Codable, Hashable {
    let key: String
    let seconds: Double
    let duration: Double
    let updated: Date
}

/** The whole app's state. Views read it from the environment. */
@MainActor
@Observable
final class AppModel {
    // Saved (RootView saves each one when it changes).
    var settings: AppSettings = Store.load("settings", AppSettings.self) ?? AppSettings()
    var sources: [Source] = SourceVault.opened(Store.load("sources", [Source].self) ?? [])
    var guides: [GuideSource] = Store.load("guides", [GuideSource].self) ?? []
    var favourites: [String] = Store.load("favourites", [String].self) ?? []
    var recent: [String] = Store.load("recent", [String].self) ?? []
    var vodFavourites: [VodItem] = Store.load("vodFavourites", [VodItem].self) ?? []
    var resume: [ResumePoint] = Store.load("resume", [ResumePoint].self) ?? []
    var lockedGroups: Set<String> = Store.load("lockedGroups", Set<String>.self) ?? []
    var pin: String = PinVault.load()
    /** Movies and shows opened lately, for Continue watching. */
    var vodHistory: [VodItem] = Store.load("vodHistory", [VodItem].self) ?? []

    init() {
        ThemeStore.shared.set(theme: settings.theme, accent: settings.accent)
        // Posters and logos are kept between runs instead of being downloaded each time a list scrolls.
        URLCache.shared = URLCache(memoryCapacity: 40 << 20, diskCapacity: 250 << 20)
    }

    /** Set while taking App Store screenshots, so nothing is written. */
    @ObservationIgnored var savingOff = false

    func persist() {
        guard !savingOff else { return }
        Store.save("settings", settings); Store.save("guides", guides)
        Store.save("sources", SourceVault.sealed(sources))
        Store.save("favourites", favourites); Store.save("recent", recent); Store.save("vodFavourites", vodFavourites)
        Store.save("resume", resume); Store.save("lockedGroups", lockedGroups); PinVault.save(pin)
        Store.save("vodHistory", vodHistory)
    }

    // Live TV
    private(set) var catalogs: [String: Catalog] = [:]
    private(set) var groups: [ChannelGroup] = []
    private(set) var channels: [Channel] = []
    @ObservationIgnored private var byGroup: [String: [Channel]] = [:]
    @ObservationIgnored private var byId: [String: Channel] = [:]
    private(set) var channelState: LoadState = .idle
    private(set) var sourceErrors: [String: String] = [:]

    // Guides
    private(set) var guide = GuideSet()
    private(set) var guideState: LoadState = .idle
    private(set) var guideNote = ""
    private(set) var guideReport: [String] = []
    /** Changes whenever the guide is replaced, so views showing programmes redraw. */
    private(set) var guideVersion = 0

    /** Ticks every 30 seconds for "now playing" lines and progress bars. */
    private(set) var now = Date()

    var nowPlaying: PlayRequest?
    var pinPrompt: PinPrompt?
    /** True once the PIN was entered in this run of the app. */
    var unlocked = false
    var livePick: GroupPick = .all

    let movies = VodBrowser(shows: false)
    let shows = VodBrowser(shows: true)

    @ObservationIgnored private var started = false

    func start() {
        guard !started else { return }
        started = true
        Task { await reloadChannels() }
        Task {
            while true {
                try? await Task.sleep(nanoseconds: 30_000_000_000)
                now = Date()
            }
        }
    }

    /** Logins that offer movies and shows (every kind except M3U). */
    var vodSources: [Source] { sources.filter { $0.enabled && $0.kind != .m3u } }
    func source(_ id: String) -> Source? { sources.first { $0.id == id } }
    func channel(_ id: String) -> Channel? { byId[id] }

    // MARK: - Loading

    func reloadChannels() async {
        channelState = .loading
        let enabled = sources.filter(\.enabled)
        let format = settings.liveFormat
        var results: [String: Catalog] = [:]
        var errors: [String: String] = [:]
        await withTaskGroup(of: (String, Catalog?, String?).self) { group in
            for s in enabled {
                group.addTask { await AppModel.fetch(s, liveFormat: format) }
            }
            for await (id, catalog, error) in group {
                if let catalog { results[id] = catalog }
                if let error { errors[id] = error }
            }
        }
        catalogs = results
        sourceErrors = errors
        var g: [ChannelGroup] = [], c: [Channel] = []
        for s in enabled { if let cat = results[s.id] { g += cat.groups; c += cat.channels } }
        groups = g
        channels = c
        byGroup = Dictionary(grouping: c, by: \.groupId)
        byId = Dictionary(c.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        if enabled.isEmpty { channelState = .idle }
        else if c.isEmpty { channelState = .failed(errors.values.first ?? "No channels found.") }
        else { channelState = .ready }
        movies.reset(); shows.reset()
        await reloadGuides()
    }

    /** One playlist, from the network, or from the last copy when the network fails. Returns (source id, catalog, error). */
    nonisolated static func fetch(_ s: Source, liveFormat: String) async -> (String, Catalog?, String?) {
        let file = Store.cacheFile("catalog-\(s.id).json")
        do {
            let catalog: Catalog
            switch s.kind {
            case .xtream: catalog = try await XtreamClient(s).liveCatalog(liveExtension: liveFormat)
            case .m3u:
                let text = try await Http.text(s.url)
                catalog = M3UParser.parse(text, sourceId: s.id)
            case .demo: return (s.id, Demo.catalog(sourceId: s.id), nil)
            }
            if catalog.channels.isEmpty { throw RelayError.empty("\(s.name) has no channels.") }
            if let d = try? JSONEncoder().encode(catalog) { try? d.write(to: file) }
            return (s.id, catalog, nil)
        } catch {
            let message = "\(s.name): \(describe(error))"
            if let d = try? Data(contentsOf: file), let old = try? JSONDecoder().decode(Catalog.self, from: d) {
                return (s.id, old, message + " Showing the last saved list.")
            }
            return (s.id, nil, message)
        }
    }

    /** The guides to use, in order: each playlist's own guide, then the extra guides in Settings order. */
    func guideList() -> [(name: String, url: String)] {
        var out: [(name: String, url: String)] = []
        for s in sources where s.enabled && s.useProviderGuide {
            let u: String?
            switch s.kind {
            case .xtream: u = XtreamClient(s).urls.xmltv()
            case .m3u: u = catalogs[s.id]?.guideURL
            case .demo: u = Demo.guideAddress
            }
            if let u { out.append((name: "\(s.name) guide", url: u)) }
        }
        for g in guides where g.enabled && !g.url.isEmpty { out.append((name: g.name, url: g.url)) }
        return out
    }

    func reloadGuides(force: Bool = false) async {
        let list = guideList()
        guard !list.isEmpty else {
            guide = GuideSet(); guideVersion += 1; guideState = .idle; guideReport = []
            return
        }
        guideState = .loading
        let shift = settings.guideShiftHours
        var indexes: [EpgIndex] = []
        var report: [String] = []
        for (i, g) in list.enumerated() {
            guideNote = "Loading guide \(i + 1) of \(list.count): \(g.name)"
            do {
                let idx = try await AppModel.loadGuide(g.url, shiftHours: shift, force: force)
                indexes.append(idx)
                report.append("\(g.name): \(idx.programmeCount) programmes")
            } catch {
                report.append("\(g.name): \(describe(error))")
            }
        }
        guide = GuideSet(indexes)
        guideVersion += 1
        guideReport = report
        guideNote = ""
        guideState = indexes.isEmpty ? .failed(report.joined(separator: "\n")) : .ready
    }

    /** Downloads a guide (kept for 12 hours) and reads it on a background thread. */
    nonisolated static func loadGuide(_ url: String, shiftHours: Double, force: Bool) async throws -> EpgIndex {
        if url == Demo.guideAddress { return Demo.guide(around: Date()) }
        let name = "guide-\(stableHash(url))"
        let xml = Store.cacheFile(name + ".xml")
        let attrs = try? FileManager.default.attributesOfItem(atPath: xml.path)
        let modified = attrs?[.modificationDate] as? Date
        if force || modified.map({ Date().timeIntervalSince($0) > 12 * 3600 }) ?? true {
            let raw = Store.cacheFile(name + ".download")
            try await Http.download(url, to: raw)
            if Gunzip.isGzip(raw) {
                try Gunzip.decompress(raw, to: xml)
                try? FileManager.default.removeItem(at: raw)
            } else {
                try? FileManager.default.removeItem(at: xml)
                try FileManager.default.moveItem(at: raw, to: xml)
            }
        }
        let from = Date().addingTimeInterval(-7 * 86400), to = Date().addingTimeInterval(4 * 86400)
        return try await Task.detached(priority: .utility) { () throws -> EpgIndex in
            guard let idx = XMLTVParser.parse(file: xml, from: from, to: to, shiftHours: shiftHours), !idx.programmes.isEmpty else {
                throw RelayError.empty("No programmes in this guide (or not an XMLTV file).")
            }
            return idx
        }.value
    }

    nonisolated static func stableHash(_ s: String) -> String {
        var h: UInt64 = 0xcbf29ce484222325
        for b in s.utf8 { h = (h ^ UInt64(b)) &* 0x100000001b3 }
        return String(h, radix: 16)
    }

    // MARK: - Channels and groups

    func isLocked(_ groupId: String) -> Bool { !pin.isEmpty && lockedGroups.contains(groupId) && !unlocked }

    /** Groups for the list. Locked ones are left out when Settings says to hide them. */
    var visibleGroups: [ChannelGroup] {
        guard settings.hideLocked, !unlocked, !pin.isEmpty else { return groups }
        return groups.filter { !lockedGroups.contains($0.id) }
    }

    func channels(_ pick: GroupPick) -> [Channel] {
        let hide = settings.hideLocked && !unlocked && !pin.isEmpty
        func shown(_ list: [Channel]) -> [Channel] { hide ? list.filter { !lockedGroups.contains($0.groupId) } : list }
        switch pick {
        case .all: return shown(channels)
        case .favourites: return shown(favourites.compactMap { byId[$0] })
        case .recent: return shown(recent.compactMap { byId[$0] })
        case .group(let id): return byGroup[id] ?? []
        }
    }

    func groupName(_ pick: GroupPick) -> String {
        switch pick {
        case .all: return "All channels"
        case .favourites: return "Favourites"
        case .recent: return "Recently watched"
        case .group(let id): return groups.first { $0.id == id }?.name ?? "Group"
        }
    }

    func isFavourite(_ ch: Channel) -> Bool { favourites.contains(ch.id) }
    func toggleFavourite(_ ch: Channel) {
        if let i = favourites.firstIndex(of: ch.id) { favourites.remove(at: i) } else { favourites.append(ch.id) }
    }

    // MARK: - PIN

    /** Runs [action] now, or after the PIN when [groupId] is locked. */
    func withPin(for groupId: String?, reason: String = "This group is locked.", _ action: @escaping () -> Void) {
        if let groupId, isLocked(groupId) { pinPrompt = PinPrompt(reason: reason, onSuccess: action) } else { action() }
    }

    /** Runs [action] after the PIN when one is set, even if already unlocked (for changing the lock itself). */
    func withPinAlways(_ action: @escaping () -> Void) {
        if pin.isEmpty { action() } else { pinPrompt = PinPrompt(reason: "Enter the PIN to change the lock.", onSuccess: action) }
    }

    func checkPin(_ entered: String) -> Bool {
        guard entered == pin else { return false }
        unlocked = true
        return true
    }

    // MARK: - Playing

    /**
     * The address to play. Xtream addresses contain the login, so lists and saved favourites hold only "live:ts" or
     * "movie:mkv" and the address is put together here.
     */
    func playURL(_ ch: Channel) -> String {
        guard ch.streamURL.hasPrefix("live:"), let id = ch.xtreamStreamId, let s = source(ch.sourceId) else { return ch.streamURL }
        return XtreamClient(s).urls.live(id, String(ch.streamURL.dropFirst(5)))
    }

    func playURL(_ m: VodItem) -> String {
        guard m.streamURL.hasPrefix("movie:"), let s = source(m.sourceId) else { return m.streamURL }
        return XtreamClient(s).urls.movie(m.id, String(m.streamURL.dropFirst(6)))
    }

    func noteWatched(_ ch: Channel) {
        recent.removeAll { $0 == ch.id }
        recent.insert(ch.id, at: 0)
        if recent.count > 40 { recent.removeLast(recent.count - 40) }
    }

    func play(_ ch: Channel, from list: [Channel]) {
        withPin(for: ch.groupId) { [self] in
            noteWatched(ch)
            let p = guide.now(ch)
            nowPlaying = PlayRequest(kind: .live, title: ch.name, subtitle: p?.title, url: playURL(ch), channel: ch,
                                     zapList: zappable(list, from: ch), resumeKey: nil, startSeconds: 0)
        }
    }

    /**
     * The channels Up and Down may reach from [ch]. Locked ones are left out until the PIN has been entered: changing
     * channel in the player must not be a way around the lock.
     */
    func zappable(_ list: [Channel], from ch: Channel) -> [Channel] {
        let open = list.filter { !isLocked($0.groupId) || $0.id == ch.id }
        return open.contains { $0.id == ch.id } ? open : [ch] + open
    }

    /** Opens several channels at once (up to four; two on iPhone). Locked ones are left out. */
    func playMulti(_ list: [Channel]) {
        nowPlaying = PlayRequest(kind: .multi, title: "Multi-view", subtitle: nil, url: "", channel: nil,
                                 zapList: list.filter { !isLocked($0.groupId) }, resumeKey: nil, startSeconds: 0)
    }

    /** The app went out of sight: ask for the PIN again next time. */
    func relock() { unlocked = false }

    func catchupURL(_ ch: Channel, _ p: Programme) -> String? {
        let now = Date()
        guard ch.archiveDays > 0, p.start < now, p.start > now.addingTimeInterval(-Double(ch.archiveDays) * 86400) else { return nil }
        if let sid = ch.xtreamStreamId, let src = source(ch.sourceId) {
            let minutes = max(1, Int((p.end.timeIntervalSince(p.start) / 60).rounded(.up)))
            return XtreamClient(src).urls.timeshift(sid, minutes: minutes, start: p.start, ext: settings.liveFormat,
                                                    zone: settings.catchupServerTime ? catalogs[ch.sourceId]?.serverTimeZone : nil)
        }
        return M3UCatchup.url(ch, p, now: now)
    }

    func playCatchup(_ ch: Channel, _ p: Programme) {
        guard let url = catchupURL(ch, p) else { return }
        withPin(for: ch.groupId) { [self] in
            nowPlaying = PlayRequest(kind: .catchup, title: p.title, subtitle: "\(ch.name) · \(Fmt.dayTime(p.start))", url: url,
                                     channel: nil, zapList: [], resumeKey: nil, startSeconds: 0)
        }
    }

    private func noteWatched(_ v: VodItem) {
        vodHistory.removeAll { $0.key == v.key }
        vodHistory.insert(v, at: 0)
        if vodHistory.count > 60 { vodHistory.removeLast(vodHistory.count - 60) }
    }

    func playMovie(_ m: VodItem, fromStart: Bool = false) {
        noteWatched(m)
        nowPlaying = PlayRequest(kind: .movie, title: m.title, subtitle: m.year, url: playURL(m), channel: nil, zapList: [],
                                 resumeKey: m.key, startSeconds: fromStart ? 0 : resumePoint(m.key)?.seconds ?? 0)
    }

    func playEpisode(_ e: Episode, show: VodItem, fromStart: Bool = false) {
        noteWatched(show)
        let key = "\(show.sourceId)|ep|\(e.id)"
        nowPlaying = PlayRequest(kind: .episode, title: show.title, subtitle: "S\(e.season) E\(e.number) · \(e.title)", url: e.streamURL,
                                 channel: nil, zapList: [], resumeKey: key, startSeconds: fromStart ? 0 : resumePoint(key)?.seconds ?? 0)
    }

    func resumePoint(_ key: String) -> ResumePoint? { resume.first { $0.key == key } }

    /** Keeps the place in a movie or episode; forgets it near the start or the end. */
    func savePosition(_ key: String, seconds: Double, duration: Double) {
        resume.removeAll { $0.key == key }
        if seconds > 60, duration <= 0 || seconds < duration * 0.95 {
            resume.insert(ResumePoint(key: key, seconds: seconds, duration: duration, updated: Date()), at: 0)
            if resume.count > 300 { resume.removeLast(resume.count - 300) }
        }
    }

    // MARK: - Demo

    var hasDemo: Bool { sources.contains { $0.kind == .demo } }

    /** Adds the built-in demo (freely licensed films and test streams), to look around without a playlist. */
    func addDemo() {
        guard !hasDemo else { return }
        sources.append(Source(id: "demo", name: "Demo", kind: .demo))
        Task { await reloadChannels() }
    }

    func isFavourite(_ v: VodItem) -> Bool { vodFavourites.contains { $0.key == v.key } }
    func toggleFavourite(_ v: VodItem) {
        if let i = vodFavourites.firstIndex(where: { $0.key == v.key }) { vodFavourites.remove(at: i) } else { vodFavourites.insert(v, at: 0) }
    }
}

enum Fmt {
    static func time(_ d: Date) -> String { d.formatted(date: .omitted, time: .shortened) }
    static func dayTime(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "Today " + time(d) }
        if cal.isDateInYesterday(d) { return "Yesterday " + time(d) }
        return d.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute())
    }
    static func span(_ p: Programme) -> String { "\(time(p.start)) – \(time(p.end))" }
}
