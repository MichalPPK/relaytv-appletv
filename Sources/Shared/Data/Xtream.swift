import Foundation

/** Every address an Xtream Codes server offers. */
struct XtreamURLs {
    let base: String
    private let user: String
    private let pass: String

    init(server: String, username: String, password: String) {
        base = XtreamURLs.normalize(server)
        user = XtreamURLs.enc(username)
        pass = XtreamURLs.enc(password)
    }

    func api(_ action: String? = nil, _ params: [(String, String)] = []) -> String {
        var s = "\(base)/player_api.php?username=\(user)&password=\(pass)"
        if let action { s += "&action=\(XtreamURLs.enc(action))" }
        for (k, v) in params { s += "&\(XtreamURLs.enc(k))=\(XtreamURLs.enc(v))" }
        return s
    }

    func live(_ id: String, _ ext: String) -> String { "\(base)/live/\(user)/\(pass)/\(id).\(ext)" }
    func movie(_ id: String, _ ext: String) -> String { "\(base)/movie/\(user)/\(pass)/\(id).\(ext)" }
    func episode(_ id: String, _ ext: String) -> String { "\(base)/series/\(user)/\(pass)/\(id).\(ext)" }
    func xmltv() -> String { "\(base)/xmltv.php?username=\(user)&password=\(pass)" }

    /** Catch-up. Panels read the start time in their own time zone; [zone] is what the server reported (UTC when it reported none). */
    func timeshift(_ id: String, minutes: Int, start: Date, ext: String, zone: String? = nil) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = zone.flatMap { TimeZone(identifier: $0) } ?? TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd:HH-mm"
        return "\(base)/timeshift/\(user)/\(pass)/\(minutes)/\(f.string(from: start))/\(id).\(ext)"
    }

    /** Accepts host:port, http://host:port/ or a pasted .../player_api.php?... link. */
    static func normalize(_ input: String) -> String {
        var s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return s }
        if !s.contains("://") { s = "http://" + s }
        if let cut = s.firstIndex(where: { $0 == "?" || $0 == "#" }) { s = String(s[..<cut]) }
        for suffix in ["/player_api.php", "/get.php", "/panel_api.php", "/c/", "/c"] where s.hasSuffix(suffix) {
            s = String(s.dropLast(suffix.count))
        }
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }

    static func enc(_ v: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return v.addingPercentEncoding(withAllowedCharacters: allowed) ?? v
    }
}

/** Talks to an Xtream Codes server. */
struct XtreamClient {
    let source: Source
    let urls: XtreamURLs

    init(_ source: Source) {
        self.source = source
        urls = XtreamURLs(server: source.server, username: source.username, password: source.password)
    }

    private func json(_ address: String) async throws -> Any {
        let d = try await Http.data(address)
        return try JSONSerialization.jsonObject(with: d, options: [.fragmentsAllowed])
    }

    private func array(_ address: String) async throws -> [[String: Any]] {
        let j = try await json(address)
        if let a = j as? [[String: Any]] { return a }
        if let a = j as? [Any] { return a.compactMap { $0 as? [String: Any] } }
        // Some panels send an object keyed by id instead of an array.
        if let o = j as? [String: Any] { return o.values.compactMap { $0 as? [String: Any] } }
        return []
    }

    /** Checks the login. Returns the server's time zone, if it reports one. */
    @discardableResult
    func login() async throws -> String? {
        guard let o = try await json(urls.api()) as? [String: Any], let info = o["user_info"] as? [String: Any] else {
            throw RelayError.login("This does not look like an Xtream server. Check the address.")
        }
        if info.int("auth") == 0 { throw RelayError.login("Wrong username or password.") }
        if let status = info.str("status"), status.lowercased() != "active" { throw RelayError.login("The account is \(status.lowercased()).") }
        return (o["server_info"] as? [String: Any])?.str("timezone").flatMap { TimeZone(identifier: $0) == nil ? nil : $0 }
    }

    func liveCatalog(liveExtension: String) async throws -> Catalog {
        let zone = try await login()
        async let cats = array(urls.api("get_live_categories"))
        async let streams = array(urls.api("get_live_streams"))
        let (c, s) = try await (cats, streams)
        let sid = source.id
        var groups = c.compactMap { o -> ChannelGroup? in
            guard let id = o.str("category_id") else { return nil }
            return ChannelGroup(id: "\(sid)|\(id)", name: o.str("category_name") ?? id, sourceId: sid)
        }
        var known = Set(groups.map(\.id))
        var channels: [Channel] = []
        channels.reserveCapacity(s.count)
        for (i, o) in s.enumerated() {
            guard let id = o.str("stream_id") else { continue }
            let cat = o.str("category_id") ?? "0"
            let gid = "\(sid)|\(cat)"
            if known.insert(gid).inserted { groups.append(ChannelGroup(id: gid, name: M3UParser.ungrouped, sourceId: sid)) }
            let archive = o.int("tv_archive") == 1 ? max(1, o.int("tv_archive_duration") ?? 1) : 0
            channels.append(Channel(
                id: "\(sid)|\(id)", sourceId: sid, number: o.int("num") ?? i + 1,
                name: o.str("name") ?? id, groupId: gid,
                logo: o.str("stream_icon").flatMap { $0.hasPrefix("http") ? $0 : nil },
                streamURL: "live:\(liveExtension)", // the real address holds the login, so it is made when playing
                epgId: o.str("epg_channel_id").flatMap { $0.isEmpty ? nil : $0 },
                archiveDays: archive, catchupType: nil, catchupSource: nil, xtreamStreamId: id
            ))
        }
        return Catalog(groups: groups, channels: channels, guideURL: nil, serverTimeZone: zone)
    }

    func categories(shows: Bool) async throws -> [VodCategory] {
        if source.kind == .demo { return Demo.categories(shows: shows) }
        return try await array(urls.api(shows ? "get_series_categories" : "get_vod_categories")).compactMap { o -> VodCategory? in
            guard let id = o.str("category_id") else { return nil }
            return VodCategory(id: id, name: o.str("category_name") ?? id)
        }
    }

    /** Movies or shows in one category, or all of them when [category] is nil (used by search). */
    func items(shows: Bool, category: String?) async throws -> [VodItem] {
        if source.kind == .demo { return Demo.items(shows: shows, category: category, sourceId: source.id) }
        let action = shows ? "get_series" : "get_vod_streams"
        let address = category.map { urls.api(action, [("category_id", $0)]) } ?? urls.api(action)
        let sid = source.id
        return try await array(address).compactMap { o -> VodItem? in
            guard let id = o.str(shows ? "series_id" : "stream_id") else { return nil }
            let ext = o.str("container_extension").flatMap { $0.isEmpty ? nil : $0 } ?? "mp4"
            let poster = (shows ? (o.str("cover") ?? o.str("stream_icon")) : o.str("stream_icon")).flatMap { $0.hasPrefix("http") ? $0 : nil }
            let year = (o.str("year") ?? o.str("releaseDate") ?? o.str("release_date")).map { String($0.prefix(4)) }.flatMap { $0.isEmpty ? nil : $0 }
            let rating = o.str("rating").flatMap { $0.isEmpty || $0 == "0" ? nil : $0 }
            return VodItem(id: id, sourceId: sid, title: o.str("name") ?? id, categoryId: o.str("category_id") ?? category ?? "",
                           poster: poster, year: year, rating: rating,
                           streamURL: shows ? "" : "movie:\(ext)",
                           added: o.int(shows ? "last_modified" : "added") ?? o.int("added") ?? 0,
                           genre: o.str("genre").flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 })
        }
    }

    func movieDetail(_ id: String) async throws -> VodDetail {
        if source.kind == .demo { return Demo.movieDetail(id) }
        guard let o = try await json(urls.api("get_vod_info", [("vod_id", id)])) as? [String: Any],
              let info = o["info"] as? [String: Any] else { return VodDetail() }
        return detail(info)
    }

    private func detail(_ info: [String: Any]) -> VodDetail {
        func s(_ k: String) -> String? { info.str(k).flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 } }
        let backdrop = (info["backdrop_path"] as? [Any])?.first as? String
        return VodDetail(plot: s("plot") ?? s("description"), genre: s("genre"), duration: s("duration"),
                         cast: s("cast") ?? s("actors"), director: s("director"), backdrop: backdrop)
    }

    func showDetail(_ seriesId: String) async throws -> ShowDetail {
        if source.kind == .demo { return Demo.showDetail(seriesId) }
        guard let o = try await json(urls.api("get_series_info", [("series_id", seriesId)])) as? [String: Any] else {
            return ShowDetail(info: VodDetail(), episodes: [])
        }
        var episodes: [Episode] = []
        func add(_ season: String?, _ e: [String: Any]) {
            guard let id = e.str("id") else { return }
            let ext = e.str("container_extension").flatMap { $0.isEmpty ? nil : $0 } ?? "mp4"
            let info = e["info"] as? [String: Any]
            episodes.append(Episode(id: id, title: e.str("title") ?? "Episode",
                                    season: e.int("season") ?? Int(season ?? "") ?? 1, number: e.int("episode_num") ?? 0,
                                    streamURL: urls.episode(id, ext), plot: info?.str("plot")))
        }
        if let map = o["episodes"] as? [String: Any] {
            for (season, list) in map { (list as? [Any])?.compactMap { $0 as? [String: Any] }.forEach { add(season, $0) } }
        } else if let list = o["episodes"] as? [Any] {
            for season in list { (season as? [Any])?.compactMap { $0 as? [String: Any] }.forEach { add(nil, $0) } }
        }
        episodes.sort { ($0.season, $0.number) < ($1.season, $1.number) }
        return ShowDetail(info: detail(o["info"] as? [String: Any] ?? [:]), episodes: episodes)
    }
}
