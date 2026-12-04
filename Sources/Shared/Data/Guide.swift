import Foundation
import Compression

/** Unpacks .gz guides. Apple's zlib is raw DEFLATE, so the gzip header and trailer are skipped by hand. */
enum Gunzip {
    static func isGzip(_ url: URL) -> Bool {
        guard let h = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? h.close() }
        let b = h.readData(ofLength: 2)
        return b.count == 2 && b[b.startIndex] == 0x1f && b[b.startIndex + 1] == 0x8b
    }

    /** Length of the gzip header in [d], or nil when it is not gzip. */
    static func headerLength(_ d: Data) -> Int? {
        let b = [UInt8](d.prefix(65536))
        guard b.count >= 10, b[0] == 0x1f, b[1] == 0x8b, b[2] == 8 else { return nil }
        let flags = b[3]
        var i = 10
        if flags & 4 != 0 { guard i + 2 <= b.count else { return nil }; i += 2 + Int(b[i]) + Int(b[i + 1]) << 8 }
        if flags & 8 != 0 { while i < b.count, b[i] != 0 { i += 1 }; i += 1 }
        if flags & 16 != 0 { while i < b.count, b[i] != 0 { i += 1 }; i += 1 }
        if flags & 2 != 0 { i += 2 }
        return i <= b.count ? i : nil
    }

    static func decompress(_ src: URL, to dst: URL) throws {
        let input = try FileHandle(forReadingFrom: src)
        defer { try? input.close() }
        let size = Int(try input.seekToEnd())
        try input.seek(toOffset: 0)
        guard let header = headerLength(input.readData(ofLength: 65536)) else { throw RelayError.empty("The guide file is damaged.") }
        try input.seek(toOffset: UInt64(header))
        var remaining = size - header - 8 // the last 8 bytes are a checksum and the size
        FileManager.default.createFile(atPath: dst.path, contents: nil)
        let out = try FileHandle(forWritingTo: dst)
        defer { try? out.close() }
        let filter = try OutputFilter(.decompress, using: .zlib) { data in
            if let data { out.write(data) }
        }
        while remaining > 0 {
            let chunk = input.readData(ofLength: min(1 << 16, remaining))
            if chunk.isEmpty { break }
            remaining -= chunk.count
            try filter.write(chunk)
        }
        try filter.finalize()
    }
}

/** Channel names reduced so two guides can match them: "US: Northline News HD" and "Northline News" both become "northlinenews". */
enum EpgNames {
    private static let noise: Set<String> = ["hd", "fhd", "uhd", "sd", "4k", "hevc", "h265", "raw", "50fps", "60fps", "plus"]

    static func normalize(_ name: String) -> String {
        var s = name.lowercased().trimmingCharacters(in: .whitespaces)
        if let r = s.range(of: "^[a-z]{2,3}\\s*[:|]\\s*", options: .regularExpression) { s.removeSubrange(r) }
        s = s.replacingOccurrences(of: "[\\[(][^\\])]*[\\])]", with: " ", options: .regularExpression)
        let words = s.split(whereSeparator: { !($0.isASCII && ($0.isLetter || $0.isNumber)) }).map(String.init).filter { !noise.contains($0) }
        let joined = words.joined()
        return joined.isEmpty ? String(name.lowercased().filter { $0.isLetter || $0.isNumber }) : joined
    }
}

/** One guide's programmes, by the guide's channel id (lower case), and its channel names for matching by name. */
final class EpgIndex: @unchecked Sendable {
    var programmes: [String: [Programme]] = [:]
    var names: [String: String] = [:]
    var programmeCount: Int { programmes.values.reduce(0) { $0 + $1.count } }
}

/** Streams an XMLTV file, keeping only programmes inside [from, to). */
final class XMLTVParser: NSObject, XMLParserDelegate {
    private let from: Date, to: Date, shift: TimeInterval
    let index = EpgIndex()

    private var channelId: String?
    private var progChannel: String?, progStart: Date?, progEnd: Date?
    private var title: String?, desc: String?
    private var text = ""
    private var collecting = false

    init(from: Date, to: Date, shiftHours: Double) {
        self.from = from; self.to = to; self.shift = shiftHours * 3600
    }

    static func parse(file: URL, from: Date, to: Date, shiftHours: Double) -> EpgIndex? {
        guard let stream = InputStream(url: file) else { return nil }
        let p = XMLTVParser(from: from, to: to, shiftHours: shiftHours)
        let x = XMLParser(stream: stream)
        x.delegate = p
        x.shouldResolveExternalEntities = false
        _ = x.parse() // a damaged tail still leaves what was read
        for (k, v) in p.index.programmes { p.index.programmes[k] = v.sorted { $0.start < $1.start } }
        return p.index
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String] = [:]) {
        switch name {
        case "channel":
            channelId = a["id"]?.lowercased()
        case "display-name":
            if channelId != nil { text = ""; collecting = true }
        case "programme":
            progChannel = a["channel"]?.lowercased()
            progStart = a["start"].flatMap(XMLTVParser.time).map { $0.addingTimeInterval(shift) }
            progEnd = a["stop"].flatMap(XMLTVParser.time).map { $0.addingTimeInterval(shift) }
            title = nil; desc = nil
        case "title", "desc":
            if progChannel != nil { text = ""; collecting = true }
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if collecting { text += string }
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        switch name {
        case "display-name":
            if let id = channelId {
                let key = EpgNames.normalize(text)
                if !key.isEmpty, index.names[key] == nil { index.names[key] = id }
            }
            collecting = false
        case "channel":
            channelId = nil
        case "title":
            if title == nil { title = text.trimmingCharacters(in: .whitespacesAndNewlines) }
            collecting = false
        case "desc":
            if desc == nil { desc = text.trimmingCharacters(in: .whitespacesAndNewlines) }
            collecting = false
        case "programme":
            if let ch = progChannel, let s = progStart {
                let e = progEnd ?? s.addingTimeInterval(1800)
                if e > from, s < to, e > s {
                    index.programmes[ch, default: []].append(Programme(start: s, end: e, title: title ?? "No title", desc: desc))
                }
            }
            progChannel = nil
        default:
            break
        }
    }

    /** "20240131203000 +0100" (offset optional, seconds optional). Parsed by hand: a DateFormatter is slow for 200 000 programmes. */
    static func time(_ s: String) -> Date? {
        let u = Array(s.utf8)
        func num(_ a: Int, _ n: Int) -> Int? {
            guard a + n <= u.count else { return nil }
            var v = 0
            for i in a..<(a + n) { let c = Int(u[i]) - 48; guard c >= 0, c <= 9 else { return nil }; v = v * 10 + c }
            return v
        }
        guard let y = num(0, 4), let mo = num(4, 2), let d = num(6, 2), let h = num(8, 2), let mi = num(10, 2) else { return nil }
        let sec = num(12, 2) ?? 0
        var offset = 0
        if let sign = u.firstIndex(where: { $0 == 43 || $0 == 45 }), sign >= 12, let oh = num(sign + 1, 2), let om = num(sign + 3, 2) {
            offset = (oh * 3600 + om * 60) * (u[sign] == 45 ? -1 : 1)
        }
        // Days since 1970-01-01 (Howard Hinnant's days_from_civil).
        let yy = mo <= 2 ? y - 1 : y
        let era = (yy >= 0 ? yy : yy - 399) / 400
        let yoe = yy - era * 400
        let doy = (153 * (mo + (mo > 2 ? -3 : 9)) + 2) / 5 + d - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        let days = era * 146097 + doe - 719468
        return Date(timeIntervalSince1970: TimeInterval(days * 86400 + h * 3600 + mi * 60 + sec - offset))
    }
}

/**
 * All guides together. For each channel the first guide that knows it gives the programmes; later guides only fill
 * the times the earlier ones leave empty. A channel is found by its guide id first, then by its name.
 */
final class GuideSet {
    private(set) var guides: [EpgIndex] = []
    private var cache: [String: [Programme]] = [:]

    init(_ guides: [EpgIndex] = []) { self.guides = guides }

    var isEmpty: Bool { guides.allSatisfy { $0.programmes.isEmpty } }

    func programmes(for ch: Channel) -> [Programme] {
        if let c = cache[ch.id] { return c }
        var merged: [Programme] = []
        for g in guides {
            guard let list = lookup(g, ch), !list.isEmpty else { continue }
            if merged.isEmpty { merged = list; continue }
            let extra = list.filter { e in !merged.contains { o in e.start < o.end && o.start < e.end } }
            if !extra.isEmpty { merged = (merged + extra).sorted { $0.start < $1.start } }
        }
        cache[ch.id] = merged
        return merged
    }

    private func lookup(_ g: EpgIndex, _ ch: Channel) -> [Programme]? {
        if let id = ch.epgId?.lowercased() {
            if let p = g.programmes[id] { return p }
            if let byName = g.names[EpgNames.normalize(id)], let p = g.programmes[byName] { return p }
        }
        if let byName = g.names[EpgNames.normalize(ch.name)] { return g.programmes[byName] }
        return nil
    }

    func now(_ ch: Channel, at date: Date = Date()) -> Programme? { programmes(for: ch).first { $0.isOn(at: date) } }

    func next(_ ch: Channel, at date: Date = Date()) -> Programme? { programmes(for: ch).first { $0.start >= date } }

    func between(_ ch: Channel, _ a: Date, _ b: Date) -> [Programme] { programmes(for: ch).filter { $0.end > a && $0.start < b } }
}
