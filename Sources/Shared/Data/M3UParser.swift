import Foundation

/** Extended M3U playlists (#EXTINF with tvg-* attributes). */
enum M3UParser {
    static let ungrouped = "Other"

    struct Entry {
        let name: String
        let url: String
        let attributes: [String: String]
        let group: String?
    }

    /** key="value" pairs, keys in lower case. Written by hand: much faster than a regular expression on 100 000 lines. */
    static func attributes(_ s: Substring) -> [String: String] {
        var out: [String: String] = [:]
        let chars = Array(s.unicodeScalars)
        var i = 0
        while i < chars.count {
            // key
            var k = i
            while k < chars.count, isKeyChar(chars[k]) { k += 1 }
            if k > i, k + 1 < chars.count, chars[k] == "=", chars[k + 1] == "\"" {
                let key = String(String.UnicodeScalarView(chars[i..<k])).lowercased()
                var v = k + 2
                while v < chars.count, chars[v] != "\"" { v += 1 }
                out[key] = String(String.UnicodeScalarView(chars[(k + 2)..<min(v, chars.count)]))
                i = v + 1
            } else {
                i = max(k, i + 1)
            }
        }
        return out
    }

    private static func isKeyChar(_ c: Unicode.Scalar) -> Bool {
        (c >= "a" && c <= "z") || (c >= "A" && c <= "Z") || (c >= "0" && c <= "9") || c == "_" || c == "-"
    }

    private static func firstUnquotedComma(_ s: Substring) -> Substring.Index? {
        var inQuotes = false
        var i = s.startIndex
        while i < s.endIndex {
            let c = s[i]
            if c == "\"" { inQuotes.toggle() } else if c == ",", !inQuotes { return i }
            i = s.index(after: i)
        }
        return nil
    }

    /** The guide address in the #EXTM3U header (url-tvg or x-tvg-url), first one if several. */
    static func headerGuide(_ text: String) -> String? {
        for line in text.split(whereSeparator: \.isNewline).prefix(5) {
            let l = line.trimmingCharacters(in: .whitespaces)
            guard l.uppercased().hasPrefix("#EXTM3U") else { continue }
            let a = attributes(Substring(l))
            let raw = a["url-tvg"] ?? a["x-tvg-url"]
            return raw?.split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) }.flatMap { $0.isEmpty ? nil : $0 }
        }
        return nil
    }

    static func entries(_ text: String) -> [Entry] {
        var out: [Entry] = []
        var name: String?
        var attrs: [String: String] = [:]
        var group: String?
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "\u{FEFF}", with: "")
            if line.isEmpty { continue }
            let upper = line.prefix(8).uppercased()
            if upper.hasPrefix("#EXTINF:") {
                let body = line.dropFirst(8)
                let comma = firstUnquotedComma(body)
                let head = comma.map { body[body.startIndex..<$0] } ?? body
                name = comma.map { body[body.index(after: $0)...].trimmingCharacters(in: .whitespaces) } ?? ""
                attrs = attributes(head)
                if let g = attrs["group-title"], !g.trimmingCharacters(in: .whitespaces).isEmpty { group = g }
            } else if upper.hasPrefix("#EXTGRP:") {
                let g = line.dropFirst(8).trimmingCharacters(in: .whitespaces)
                group = g.isEmpty ? nil : g
            } else if line.hasPrefix("#") {
                continue
            } else {
                let n = (name?.isEmpty == false ? name : nil) ?? attrs["tvg-name"] ?? line
                out.append(Entry(name: n, url: line, attributes: attrs, group: group))
                name = nil; attrs = [:]; group = nil
            }
        }
        return out
    }

    static func parse(_ text: String, sourceId: String) -> Catalog {
        let list = entries(text)
        var groupNames: [String] = []
        var seen = Set<String>()
        var channels: [Channel] = []
        channels.reserveCapacity(list.count)
        for (index, e) in list.enumerated() {
            let g = e.group ?? ungrouped
            if seen.insert(g).inserted { groupNames.append(g) }
            let catchupSource = e.attributes["catchup-source"].flatMap { $0.isEmpty ? nil : $0 }
            var catchup = e.attributes["catchup"]?.trimmingCharacters(in: .whitespaces).lowercased()
            if catchup?.isEmpty ?? true { catchup = catchupSource != nil ? "default" : nil }
            channels.append(Channel(
                id: "\(sourceId)|m\(index + 1)",
                sourceId: sourceId,
                number: Int(e.attributes["tvg-chno"] ?? "") ?? index + 1,
                name: e.name,
                groupId: "\(sourceId)|\(g)",
                logo: e.attributes["tvg-logo"].flatMap { $0.isEmpty ? nil : $0 },
                streamURL: e.url,
                epgId: e.attributes["tvg-id"].flatMap { $0.isEmpty ? nil : $0 },
                archiveDays: Int(e.attributes["catchup-days"] ?? "") ?? (catchup != nil ? 7 : 0),
                catchupType: catchup,
                catchupSource: catchupSource,
                xtreamStreamId: nil
            ))
        }
        return Catalog(groups: groupNames.map { ChannelGroup(id: "\(sourceId)|\($0)", name: $0, sourceId: sourceId) },
                       channels: channels, guideURL: headerGuide(text))
    }
}

/** Replay addresses for M3U channels, from their catchup attributes. */
enum M3UCatchup {
    static func url(_ ch: Channel, _ p: Programme, now: Date) -> String? {
        guard let type = ch.catchupType else { return nil }
        let startS = Int(p.start.timeIntervalSince1970), endS = Int(p.end.timeIntervalSince1970)
        let nowS = Int(now.timeIntervalSince1970), dur = endS - startS
        let base = ch.streamURL

        func fill(_ template: String) -> String {
            var r = template
            let numbers: [(String, Int)] = [("start", startS), ("utc", startS), ("end", endS), ("utcend", endS), ("duration", dur),
                                            ("timestamp", nowS), ("lutc", nowS), ("offset", nowS - startS)]
            for (k, v) in numbers { r = r.replacingOccurrences(of: "${\(k)}", with: "\(v)").replacingOccurrences(of: "{\(k)}", with: "\(v)") }
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = TimeZone(identifier: "UTC")!
            let c = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: p.start)
            let parts: [(String, String)] = [("Y", String(format: "%04d", c.year ?? 0)), ("m", String(format: "%02d", c.month ?? 0)),
                                             ("d", String(format: "%02d", c.day ?? 0)), ("H", String(format: "%02d", c.hour ?? 0)),
                                             ("M", String(format: "%02d", c.minute ?? 0)), ("S", String(format: "%02d", c.second ?? 0))]
            for (k, v) in parts { r = r.replacingOccurrences(of: "{\(k)}", with: v) }
            return r
        }

        switch type {
        case "default":
            guard let src = ch.catchupSource else { return nil }
            let f = fill(src)
            return f.lowercased().hasPrefix("http") ? f : base + f
        case "append":
            guard let src = ch.catchupSource else { return nil }
            return base + fill(src)
        case "shift", "timeshift":
            return base + (base.contains("?") ? "&" : "?") + "utc=\(startS)&lutc=\(nowS)"
        case "fs", "flussonic", "flussonic-hls", "flussonic-ts":
            guard let slash = base.lastIndex(of: "/") else { return nil }
            let ext = base[slash...].contains("m3u8") ? "m3u8" : "ts"
            return "\(base[..<slash])/archive-\(startS)-\(dur).\(ext)"
        default:
            return nil
        }
    }
}
