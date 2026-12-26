import Foundation

/**
 * Test builds only: "-shot guide" (or live, movies, movie, multi, player, themes, tips, welcome) opens the app on that screen with the demo
 * and saves nothing. tools/screenshots.sh uses it to take the App Store pictures. Does nothing in a release build.
 */
@MainActor enum ShotMode {
    static func apply(to model: AppModel) -> Bool {
        #if DEBUG
        guard let shot = UserDefaults.standard.string(forKey: "shot") else { return false }
        model.savingOff = true
        model.settings = AppSettings()
        model.guides = []
        model.lockedGroups = []
        model.pin = ""
        model.recent = []
        model.sources = shot == "welcome" ? [] : [Source(id: "demo", name: "Demo", kind: .demo)]
        model.favourites = ["demo|meadow", "demo|canal"]
        switch shot {
        case "guide", "movies", "shows", "search", "settings": model.settings.lastTab = shot
        case "movie": model.settings.lastTab = "movies"
        case "tips", "themes": model.settings.lastTab = "settings"
        default: model.settings.lastTab = "live"
        }
        if shot == "themes" { model.settings.theme = "royal"; model.settings.accent = "violet" }
        model.start()
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            let list = model.channels(.all)
            if shot == "player", let c = list.first { model.play(c, from: list) }
            if shot == "multi" { model.playMulti(Array(list.prefix(4))) }
        }
        return true
        #else
        return false
        #endif
    }
}
