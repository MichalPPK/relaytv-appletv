import Foundation

enum Http {
    #if os(tvOS)
    static let userAgent = "PRXRelayTV/2.0 (AppleTV; tvOS)"
    #elseif os(macOS)
    static let userAgent = "PRXRelayTV/2.0 (Macintosh; macOS)"
    #else
    static let userAgent = "PRXRelayTV/2.0 (iOS)"
    #endif

    static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 30
        c.timeoutIntervalForResource = 600
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.httpAdditionalHeaders = ["User-Agent": userAgent]
        return URLSession(configuration: c)
    }()

    static func url(_ s: String) throws -> URL {
        guard let u = URL(string: s.trimmingCharacters(in: .whitespacesAndNewlines)), let scheme = u.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else { throw RelayError.badAddress }
        return u
    }

    static func data(_ address: String) async throws -> Data {
        let (d, r) = try await session.data(from: try url(address))
        if let h = r as? HTTPURLResponse, !(200..<300).contains(h.statusCode) { throw RelayError.http(h.statusCode) }
        return d
    }

    static func text(_ address: String) async throws -> String {
        let d = try await data(address)
        return String(decoding: d, as: UTF8.self)
    }

    /** Downloads to [destination] (replacing it). Used for guides, which can be hundreds of MB. */
    static func download(_ address: String, to destination: URL) async throws {
        let (tmp, r) = try await session.download(from: try url(address))
        if let h = r as? HTTPURLResponse, !(200..<300).contains(h.statusCode) {
            try? FileManager.default.removeItem(at: tmp)
            throw RelayError.http(h.statusCode)
        }
        try? FileManager.default.removeItem(at: destination)
        try FileManager.default.moveItem(at: tmp, to: destination)
    }
}

/** Reads loosely typed JSON from providers: numbers may come as strings and the other way round. */
extension Dictionary where Key == String, Value == Any {
    func str(_ key: String) -> String? {
        switch self[key] {
        case let s as String: return s
        case let n as NSNumber: return n.stringValue
        default: return nil
        }
    }
    func int(_ key: String) -> Int? { str(key).flatMap { Int($0.trimmingCharacters(in: .whitespaces)) ?? Double($0).map { Int($0) } } }
}
