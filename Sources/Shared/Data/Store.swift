import Foundation

/** Everything set in Settings. Kept in UserDefaults (the only lasting storage tvOS gives an app). */
struct AppSettings: Codable, Equatable {
    /** "ts" or "m3u8" for Xtream live channels. VLC plays both; some providers only allow one. */
    var liveFormat = "ts"
    var subtitlesOn = false
    var subtitleLanguage = ""
    var audioLanguage = ""
    /** Network buffer for VLC, in milliseconds. */
    var bufferMs = 1500
    /** Hours added to every guide time (for guides with a wrong time zone). */
    var guideShiftHours = 0.0
    var sortAtoZ = true
    /** One of the built-in start-up pictures. */
    var splash = "signal"
    var theme = "midnight"
    var accent = "sky"
    /** Offer several channels at once. */
    var multiView = true
    /** Catch-up addresses use the provider's reported time zone; off = UTC. */
    var catchupServerTime = true
    /** Hide locked groups completely instead of asking for the PIN. */
    var hideLocked = false
    /** Open on the last section used. */
    var lastTab = "live"

    init() {}

    // Settings saved by an older version may lack newer keys: each falls back to its default.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings()
        liveFormat = (try? c.decode(String.self, forKey: .liveFormat)) ?? d.liveFormat
        subtitlesOn = (try? c.decode(Bool.self, forKey: .subtitlesOn)) ?? d.subtitlesOn
        subtitleLanguage = (try? c.decode(String.self, forKey: .subtitleLanguage)) ?? d.subtitleLanguage
        audioLanguage = (try? c.decode(String.self, forKey: .audioLanguage)) ?? d.audioLanguage
        bufferMs = (try? c.decode(Int.self, forKey: .bufferMs)) ?? d.bufferMs
        guideShiftHours = (try? c.decode(Double.self, forKey: .guideShiftHours)) ?? d.guideShiftHours
        sortAtoZ = (try? c.decode(Bool.self, forKey: .sortAtoZ)) ?? d.sortAtoZ
        splash = (try? c.decode(String.self, forKey: .splash)) ?? d.splash
        theme = (try? c.decode(String.self, forKey: .theme)) ?? d.theme
        accent = (try? c.decode(String.self, forKey: .accent)) ?? d.accent
        multiView = (try? c.decode(Bool.self, forKey: .multiView)) ?? d.multiView
        catchupServerTime = (try? c.decode(Bool.self, forKey: .catchupServerTime)) ?? d.catchupServerTime
        hideLocked = (try? c.decode(Bool.self, forKey: .hideLocked)) ?? d.hideLocked
        lastTab = (try? c.decode(String.self, forKey: .lastTab)) ?? d.lastTab
    }
}

/** Small typed wrapper over UserDefaults for Codable values. */
enum Store {
    private static let d = UserDefaults.standard

    static func load<T: Decodable>(_ key: String, _ type: T.Type) -> T? {
        guard let data = d.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    static func save<T: Encodable>(_ key: String, _ value: T) {
        if let data = try? JSONEncoder().encode(value) { d.set(data, forKey: key) }
    }

    static func remove(_ key: String) { d.removeObject(forKey: key) }

    /** Big, rebuildable files (playlists, guides). tvOS may clear this folder when space runs low. */
    static var cacheDir: URL {
        let u = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("relay", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    static func cacheFile(_ name: String) -> URL {
        let safe = name.map { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "." ? $0 : "_" }
        return cacheDir.appendingPathComponent(String(safe))
    }

    static func clearCache() { try? FileManager.default.removeItem(at: cacheDir) }
}

/** The parental PIN, kept in the Keychain when it is available. */
enum PinVault {
    static func load() -> String {
        if let d = Secrets.load("pin") { return String(decoding: d, as: UTF8.self) }
        return Store.load("pin", String.self) ?? ""
    }

    static func save(_ pin: String) {
        if pin.isEmpty {
            Secrets.remove("pin")
            Store.remove("pin")
        } else if Secrets.save("pin", Data(pin.utf8)) {
            Store.remove("pin")
        } else {
            Store.save("pin", pin)
        }
    }
}

/** A to Z order for movie, show and channel lists. */
enum VodSort {
    /** Lower case, accents gone, a provider's country tag ("EN| ", "[UK] ") dropped, leading symbols skipped. */
    static func key(_ title: String) -> String {
        var s = title.trimmingCharacters(in: .whitespaces)
        if let r = s.range(of: "^(\\[[A-Z]{2,3}\\]|[A-Z]{2,3}\\s*[|:])\\s*", options: .regularExpression) {
            let rest = String(s[r.upperBound...])
            if !rest.isEmpty { s = rest }
        }
        s = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX")).lowercased()
        if let i = s.firstIndex(where: { $0.isLetter || $0.isNumber }) { s = String(s[i...]) }
        return s
    }

    /** A to Z, titles starting with a digit or symbol first. Equal titles keep their order. */
    static func sorted<T>(_ items: [T], title: (T) -> String) -> [T] {
        let keyed = items.enumerated().map { (i: $0.offset, k: key(title($0.element)), v: $0.element) }
        return keyed.sorted { a, b in
            let la = a.k.first.map { $0 >= "a" && $0 <= "z" } ?? false
            let lb = b.k.first.map { $0 >= "a" && $0 <= "z" } ?? false
            if la != lb { return !la }
            if a.k != b.k { return a.k < b.k }
            return a.i < b.i
        }.map { $0.v }
    }
}
