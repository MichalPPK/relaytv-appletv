import XCTest
@testable import RelayMobile

/** The playlist, guide and address logic. Run with Product > Test (⌘U) in Xcode. */
final class DataTests: XCTestCase {
    func testM3UParsesAttributesGroupsAndGuide() {
        let text = """
        #EXTM3U url-tvg="http://g.example/epg.xml.gz,http://other/x.xml"
        #EXTINF:-1 tvg-id="news.uk" tvg-name="News" tvg-logo="http://l/n.png" group-title="UK, News" tvg-chno="101",Northline News, HD
        http://s/1.ts
        #EXTINF:-1 catchup="default" catchup-source="?utc={utc}&dur={duration}",Replay One
        #EXTGRP:Sport
        http://s/2.ts
        #EXTINF:-1,No group
        http://s/3.ts
        """
        let c = M3UParser.parse(text, sourceId: "A")
        XCTAssertEqual(c.guideURL, "http://g.example/epg.xml.gz")
        XCTAssertEqual(c.channels.count, 3)
        XCTAssertEqual(c.channels[0].name, "Northline News, HD")
        XCTAssertEqual(c.channels[0].number, 101)
        XCTAssertEqual(c.channels[0].epgId, "news.uk")
        XCTAssertEqual(c.channels[0].groupId, "A|UK, News")
        XCTAssertEqual(c.channels[1].groupId, "A|Sport")
        XCTAssertEqual(c.channels[1].archiveDays, 7)
        XCTAssertEqual(c.channels[2].groupId, "A|Other")
        XCTAssertEqual(c.groups.map(\.name), ["UK, News", "Sport", "Other"])

        let p = Programme(start: Date(timeIntervalSince1970: 1_000_000), end: Date(timeIntervalSince1970: 1_003_600), title: "x", desc: nil)
        XCTAssertEqual(M3UCatchup.url(c.channels[1], p, now: Date(timeIntervalSince1970: 1_010_000)), "http://s/2.ts?utc=1000000&dur=3600")
        XCTAssertNil(M3UCatchup.url(c.channels[0], p, now: Date()))
    }

    func testXtreamAddresses() {
        XCTAssertEqual(XtreamURLs.normalize("host.tv:8080"), "http://host.tv:8080")
        XCTAssertEqual(XtreamURLs.normalize("http://host.tv:8080/player_api.php?username=a&password=b"), "http://host.tv:8080")
        XCTAssertEqual(XtreamURLs.normalize("https://host.tv/c/ "), "https://host.tv")
        let u = XtreamURLs(server: "host.tv", username: "a b", password: "p&q")
        XCTAssertEqual(u.live("7", "ts"), "http://host.tv/live/a%20b/p%26q/7.ts")
        XCTAssertEqual(u.timeshift("7", minutes: 60, start: Date(timeIntervalSince1970: 0), ext: "ts"), "http://host.tv/timeshift/a%20b/p%26q/60/1970-01-01:00-00/7.ts")
    }

    func testXMLTVTimes() {
        XCTAssertEqual(XMLTVParser.time("19700101010000 +0100")?.timeIntervalSince1970, 0)
        XCTAssertEqual(XMLTVParser.time("20240229123000")?.timeIntervalSince1970, 1_709_209_800)
        XCTAssertEqual(XMLTVParser.time("20240229123000 -0230")?.timeIntervalSince1970, 1_709_218_800)
        XCTAssertNil(XMLTVParser.time("2024"))
    }

    func testGzipGuideParsesAndMatchesByIdAndName() throws {
        let gz = Data(base64Encoded: "H4sIAAAAAAAC/32PQUsDMRCF7/6KIQcv0iapF9FsemmLIO5Fi+ewO7TBZLIkcbX/3izWJQVxDgMz7/HmG7X+8g5GjMkGaphcCgZIXegtHRq2f90t7thaX6k8atUdDRE6sH3DCD/T8uOdadXbNDhzWpDxqPdP99CGmI/OEkJbTPC4UfzCo/g5qMQOMRyi8R4hZRNzw1biVggppBRTwc3UWRHDUGmy1s5hNVK22aF+DpHKF4r/jKrH1OmNse4Ek7VQTQvFZ4Z/eX5vyj94VrU287Tbt5eapw2B4Nr44QF8iDhzXQDwPOpvl2uur5QBAAA=")!
        let dir = FileManager.default.temporaryDirectory
        let src = dir.appendingPathComponent("t.xml.gz"), xml = dir.appendingPathComponent("t.xml")
        try gz.write(to: src)
        XCTAssertTrue(Gunzip.isGzip(src))
        try Gunzip.decompress(src, to: xml)
        let idx = try XCTUnwrap(XMLTVParser.parse(file: xml, from: Date(timeIntervalSince1970: 0), to: Date(timeIntervalSince1970: 3_000_000_000), shiftHours: 0))
        XCTAssertEqual(idx.programmes["news.uk"]?.count, 2)
        XCTAssertEqual(idx.programmes["news.uk"]?.last?.title, "Noon & more")
        XCTAssertEqual(idx.programmes["news.uk"]?.first?.desc, "Daily news")

        let set = GuideSet([idx])
        func ch(_ id: String, _ name: String, _ epg: String?) -> Channel {
            Channel(id: id, sourceId: "A", number: 1, name: name, groupId: "A|g", logo: nil, streamURL: "http://x", epgId: epg,
                    archiveDays: 0, catchupType: nil, catchupSource: nil, xtreamStreamId: nil)
        }
        XCTAssertEqual(set.programmes(for: ch("1", "Whatever", "NEWS.UK")).count, 2)
        XCTAssertEqual(set.programmes(for: ch("2", "Northline News", nil)).count, 2)
        XCTAssertEqual(set.programmes(for: ch("3", "Other", "nope")).count, 0)
    }

    func testLaterGuidesOnlyFillGaps() {
        func idx(_ list: [(Double, Double, String)]) -> EpgIndex {
            let i = EpgIndex()
            i.programmes["c"] = list.map { Programme(start: Date(timeIntervalSince1970: $0.0), end: Date(timeIntervalSince1970: $0.1), title: $0.2, desc: nil) }
            return i
        }
        let set = GuideSet([idx([(0, 100, "A"), (100, 200, "B")]), idx([(50, 150, "X"), (200, 300, "C")])])
        let c = Channel(id: "1", sourceId: "S", number: 1, name: "c", groupId: "S|g", logo: nil, streamURL: "", epgId: "c",
                        archiveDays: 0, catchupType: nil, catchupSource: nil, xtreamStreamId: nil)
        XCTAssertEqual(set.programmes(for: c).map(\.title), ["A", "B", "C"])
    }

    func testNamesAndSorting() {
        XCTAssertEqual(EpgNames.normalize("US: Northline News HD"), "northlinenews")
        XCTAssertEqual(EpgNames.normalize("Northline News (East)"), "northlinenews")
        XCTAssertEqual(VodSort.sorted(["Zorro", "[EN] Avatar", "2012", "écoute", "batman"]) { $0 }, ["2012", "[EN] Avatar", "batman", "écoute", "Zorro"])
    }

    func testCatchupUsesTheServersTimeZone() {
        let u = XtreamURLs(server: "host.tv", username: "a", password: "b")
        let start = Date(timeIntervalSince1970: 0)
        XCTAssertEqual(u.timeshift("7", minutes: 60, start: start, ext: "ts", zone: "Europe/Warsaw"), "http://host.tv/timeshift/a/b/60/1970-01-01:01-00/7.ts")
        XCTAssertEqual(u.timeshift("7", minutes: 60, start: start, ext: "ts", zone: "Not/AZone"), "http://host.tv/timeshift/a/b/60/1970-01-01:00-00/7.ts")
    }

    func testLoginsLeaveTheSettingsFile() throws {
        var vault: [String: Data] = [:]
        let full = [Source(id: "x", name: "TV", kind: .xtream, server: "http://h", username: "me", password: "secret"),
                    Source(id: "m", name: "List", kind: .m3u, url: "http://h/get?password=secret")]
        let sealed = SourceVault.sealed(full) { vault[$0] = $1; return true }
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(sealed), as: UTF8.self).contains("secret"))
        XCTAssertEqual(SourceVault.opened(sealed) { vault[$0] }, full)
        // No Keychain: nothing is lost.
        XCTAssertEqual(SourceVault.sealed(full) { _, _ in false }, full)
        XCTAssertEqual(SourceVault.opened(full) { _ in nil }, full)
    }

    @MainActor func testLockedChannelsCannotBeReachedByChangingChannel() {
        let m = AppModel()
        m.savingOff = true
        func ch(_ id: String, _ g: String) -> Channel {
            Channel(id: id, sourceId: "A", number: 1, name: id, groupId: g, logo: nil, streamURL: "http://x", epgId: nil,
                    archiveDays: 0, catchupType: nil, catchupSource: nil, xtreamStreamId: nil)
        }
        let list = [ch("1", "open"), ch("2", "adult"), ch("3", "open")]
        m.pin = "1234"; m.lockedGroups = ["adult"]; m.unlocked = false
        XCTAssertEqual(m.zappable(list, from: list[0]).map(\.id), ["1", "3"])
        m.playMulti(list)
        XCTAssertEqual(m.nowPlaying?.zapList.map(\.id), ["1", "3"])
        XCTAssertFalse(m.checkPin("0000"))
        XCTAssertTrue(m.checkPin("1234"))
        XCTAssertEqual(m.zappable(list, from: list[0]).map(\.id), ["1", "2", "3"])
        m.relock()
        XCTAssertTrue(m.isLocked("adult"))
    }

    @MainActor func testXtreamAddressesAreMadeWhenPlaying() {
        let m = AppModel()
        m.savingOff = true
        m.sources = [Source(id: "A", name: "TV", kind: .xtream, server: "h.tv", username: "u", password: "p")]
        let movie = VodItem(id: "9", sourceId: "A", title: "M", categoryId: "", poster: nil, year: nil, rating: nil, streamURL: "movie:mkv", added: 0, genre: nil)
        XCTAssertEqual(m.playURL(movie), "http://h.tv/movie/u/p/9.mkv")
    }

    func testDemoIsComplete() {
        let c = Demo.catalog(sourceId: "demo"), now = Date()
        let set = GuideSet([Demo.guide(around: now)])
        for ch in c.channels {
            XCTAssertTrue(ch.streamURL.hasPrefix("https://"))
            XCTAssertNotNil(set.now(ch, at: now), ch.name)
            XCTAssertTrue(c.groups.contains { $0.id == ch.groupId })
        }
        XCTAssertFalse(Demo.items(shows: false, category: nil, sourceId: "demo").isEmpty)
    }

    func testOldSettingsStillOpen() throws {
        let old = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"sortAtoZ":false,"splash":"default"}"#.utf8))
        XCTAssertFalse(old.sortAtoZ)
        XCTAssertEqual(old.theme, "midnight")
        XCTAssertEqual(SplashPictures.asset(old.splash), "Splash-signal")
    }
}
