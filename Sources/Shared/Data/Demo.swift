import Foundation

/**
 * The built-in demo: six channels, two films and a short series that anyone can play without a provider. App Review uses it
 * too. The films are by the Blender Foundation (CC BY) and stream from Blender's own servers; the test channels are Apple's
 * public HLS examples. The guide is invented.
 */
enum Demo {
    static let guideAddress = "demo:guide"

    private static let bunny = "https://download.blender.org/peach/bigbuckbunny_movies/BigBuckBunny_640x360.m4v"
    private static let steel = "https://video.blender.org/object-storage/web_videos/8533ea43-4271-4a57-9694-e9d0b35e1aa1-720.mp4"
    private static let llama = "https://video.blender.org/object-storage/web_videos/23f3ef79-15dc-44c5-aa45-cf92e78a4509-720.mp4"
    private static let testBasic = "https://devstreaming-cdn.apple.com/videos/streaming/examples/bipbop_16x9/bipbop_16x9_variant.m3u8"
    private static let testAdvanced = "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_fmp4/master.m3u8"

    private struct Station { let id: String, name: String, group: String, url: String, shows: [String] }

    private static let stations: [Station] = [
        Station(id: "meadow", name: "Meadow TV", group: "Animation", url: bunny,
                shows: ["Big Buck Bunny", "Butterfly Morning", "Tales from the Burrow", "The Apple Thief", "Woodland Shorts"]),
        Station(id: "llama", name: "Llama Shorts", group: "Animation", url: llama,
                shows: ["Caminandes: Llamigos", "Snow on the Plains", "Berry Trouble", "The Long Fence", "Penguin Problems"]),
        Station(id: "canal", name: "Canal Sci-Fi", group: "Films", url: steel,
                shows: ["Tears of Steel", "Robots on the Bridge", "The Dome", "Signals from Tomorrow", "Night Shift 2042"]),
        Station(id: "matinee", name: "Open Matinee", group: "Films", url: bunny,
                shows: ["Big Buck Bunny", "Matinee Preview", "Tears of Steel", "Behind the Render", "Short Film Hour"]),
        Station(id: "test1", name: "Test Card", group: "Test streams", url: testBasic,
                shows: ["Colour Bars", "Tone and Timing", "Aspect Check"]),
        Station(id: "test2", name: "Test Card HD", group: "Test streams", url: testAdvanced,
                shows: ["Subtitle Check", "Audio Tracks", "Bitrate Ladder"]),
    ]

    static func catalog(sourceId: String) -> Catalog {
        var names: [String] = []
        for s in stations where !names.contains(s.group) { names.append(s.group) }
        let channels = stations.enumerated().map { i, s in
            Channel(id: "\(sourceId)|\(s.id)", sourceId: sourceId, number: i + 1, name: s.name, groupId: "\(sourceId)|\(s.group)",
                    logo: "asset:Demo-\(s.id)", streamURL: s.url, epgId: "demo.\(s.id)", archiveDays: 0, catchupType: nil,
                    catchupSource: nil, xtreamStreamId: nil)
        }
        return Catalog(groups: names.map { ChannelGroup(id: "\(sourceId)|\($0)", name: $0, sourceId: sourceId) }, channels: channels, guideURL: nil)
    }

    /** Half-hour to ninety-minute programmes from yesterday to tomorrow, the same every time for a given day. */
    static func guide(around now: Date) -> EpgIndex {
        let index = EpgIndex()
        let day = (now.timeIntervalSince1970 / 86400).rounded(.down) * 86400
        let lengths: [Double] = [30, 60, 30, 90, 45, 60, 45]
        for (n, s) in stations.enumerated() {
            var t = day - 86400 + Double(n % 3) * 900
            var i = n
            var list: [Programme] = []
            while t < day + 2 * 86400 {
                let minutes = lengths[i % lengths.count]
                list.append(Programme(start: Date(timeIntervalSince1970: t), end: Date(timeIntervalSince1970: t + minutes * 60),
                                      title: s.shows[i % s.shows.count], desc: "Demo guide entry. Add your own playlist to see your provider's guide."))
                t += minutes * 60
                i += 1
            }
            index.programmes["demo.\(s.id)"] = list
        }
        return index
    }

    static func categories(shows: Bool) -> [VodCategory] {
        [shows ? VodCategory(id: "series", name: "Short series") : VodCategory(id: "films", name: "Open films")]
    }

    static func items(shows: Bool, category: String?, sourceId: String) -> [VodItem] {
        if shows {
            return [VodItem(id: "caminandes", sourceId: sourceId, title: "Caminandes", categoryId: "series", poster: "asset:Demo-poster-caminandes",
                            year: "2016", rating: nil, streamURL: "", added: 0, genre: "Animation")]
        }
        return [
            VodItem(id: "bunny", sourceId: sourceId, title: "Big Buck Bunny", categoryId: "films", poster: "asset:Demo-poster-bunny",
                    year: "2008", rating: nil, streamURL: bunny, added: 0, genre: "Animation"),
            VodItem(id: "steel", sourceId: sourceId, title: "Tears of Steel", categoryId: "films", poster: "asset:Demo-poster-steel",
                    year: "2012", rating: nil, streamURL: steel, added: 0, genre: "Science fiction"),
        ]
    }

    static func movieDetail(_ id: String) -> VodDetail {
        id == "bunny"
            ? VodDetail(plot: "A gentle giant rabbit has had enough of three bullying rodents. © 2008 Blender Foundation, www.bigbuckbunny.org, CC BY.",
                        genre: "Animation", duration: "10 min", cast: nil, director: "Sacha Goedegebure", backdrop: nil)
            : VodDetail(plot: "Warriors and scientists gather in Amsterdam to save the world from robots. © Blender Foundation, www.tearsofsteel.org, CC BY.",
                        genre: "Science fiction", duration: "12 min", cast: nil, director: "Ian Hubert", backdrop: nil)
    }

    static func showDetail(_ id: String) -> ShowDetail {
        ShowDetail(info: VodDetail(plot: "Koro the llama looks for food in wintry Patagonia. © Blender Foundation, CC BY."),
                   episodes: [Episode(id: "llamigos", title: "Llamigos", season: 1, number: 3, streamURL: llama, plot: nil)])
    }
}
