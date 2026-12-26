import Foundation

/** A playlist login: an Xtream Codes server or an M3U address. Several can be added and used together. */
struct Source: Codable, Identifiable, Hashable {
    enum Kind: String, Codable { case xtream, m3u, demo }

    var id: String = UUID().uuidString
    var name: String
    var kind: Kind
    var server: String = ""
    var username: String = ""
    var password: String = ""
    var url: String = ""
    var enabled: Bool = true
    /** Use the guide the provider offers (Xtream xmltv.php, or the playlist's url-tvg). */
    var useProviderGuide: Bool = true
}

/** An extra TV guide (XMLTV, plain or .gz). Guides are used in list order; a later one fills gaps an earlier one leaves. */
struct GuideSource: Codable, Identifiable, Hashable {
    var id: String = UUID().uuidString
    var name: String
    var url: String
    var enabled: Bool = true
}

struct ChannelGroup: Identifiable, Hashable, Codable {
    /** "<source id>|<group name>" so groups of the same name in two playlists stay apart. */
    let id: String
    let name: String
    let sourceId: String
}

struct Channel: Identifiable, Hashable, Codable {
    /** "<source id>|<id in that playlist>". */
    let id: String
    let sourceId: String
    let number: Int
    let name: String
    let groupId: String
    let logo: String?
    let streamURL: String
    /** tvg-id or Xtream epg_channel_id. */
    let epgId: String?
    /** Days of catch-up the provider keeps; 0 = none. */
    let archiveDays: Int
    /** M3U catch-up style ("default", "append", "shift", "flussonic"); nil for Xtream (which uses timeshift). */
    let catchupType: String?
    let catchupSource: String?
    /** Xtream stream id, for catch-up addresses. */
    let xtreamStreamId: String?
}

struct Programme: Hashable, Codable {
    let start: Date
    let end: Date
    let title: String
    let desc: String?

    func isOn(at now: Date) -> Bool { start <= now && now < end }
    func progress(at now: Date) -> Double {
        let total = end.timeIntervalSince(start)
        return total > 0 ? min(1, max(0, now.timeIntervalSince(start) / total)) : 0
    }
}

struct VodCategory: Identifiable, Hashable { let id: String; let name: String }

struct VodItem: Identifiable, Hashable, Codable {
    let id: String
    let sourceId: String
    let title: String
    let categoryId: String
    let poster: String?
    let year: String?
    let rating: String?
    /** Empty for shows; their episodes have the addresses. */
    let streamURL: String
    let added: Int
    let genre: String?

    var key: String { "\(sourceId)|\(id)" }
}

struct VodDetail: Hashable {
    var plot: String?
    var genre: String?
    var duration: String?
    var cast: String?
    var director: String?
    var backdrop: String?
}

struct Episode: Identifiable, Hashable {
    let id: String
    let title: String
    let season: Int
    let number: Int
    let streamURL: String
    let plot: String?
}

struct ShowDetail { let info: VodDetail; let episodes: [Episode] }

/** One playlist's channels. */
struct Catalog: Codable {
    var groups: [ChannelGroup]
    var channels: [Channel]
    /** Guide address the playlist itself names (M3U url-tvg / x-tvg-url). */
    var guideURL: String?
    /** The provider's own time zone ("Europe/London"), which its catch-up addresses use. */
    var serverTimeZone: String? = nil
    static let empty = Catalog(groups: [], channels: [], guideURL: nil)
}

enum RelayError: LocalizedError {
    case badAddress
    case http(Int)
    case login(String)
    case empty(String)

    var errorDescription: String? {
        switch self {
        case .badAddress: return "That address is not valid."
        case .http(let code): return code == 401 || code == 403 ? "The server refused the login (\(code))." : "The server answered with error \(code)."
        case .login(let why): return why
        case .empty(let what): return what
        }
    }
}

/** A friendly message for any error, without addresses (which can hold passwords). */
func describe(_ error: Error) -> String {
    if let r = error as? RelayError { return r.errorDescription ?? "Something went wrong." }
    let ns = error as NSError
    if ns.domain == NSURLErrorDomain {
        switch ns.code {
        case NSURLErrorNotConnectedToInternet: return "No internet connection."
        case NSURLErrorTimedOut: return "The server took too long to answer."
        case NSURLErrorCannotFindHost, NSURLErrorDNSLookupFailed: return "The server name could not be found."
        case NSURLErrorCannotConnectToHost: return "Could not connect to the server."
        default: return "Network problem (\(ns.code))."
        }
    }
    return "Something went wrong."
}
