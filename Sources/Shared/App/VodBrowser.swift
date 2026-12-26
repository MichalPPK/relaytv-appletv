import Foundation
import Observation

/** Movies or shows from Xtream logins: the categories of one login, and the titles of the chosen category. */
@MainActor
@Observable
final class VodBrowser {
    /** The list to show next to the categories. */
    enum Pick: Hashable {
        case favourites, continueWatching
        case category(String)
    }

    let shows: Bool
    var sourceId: String?
    private(set) var categories: [VodCategory] = []
    private(set) var categoryState: LoadState = .idle
    var pick: Pick?
    private(set) var items: [VodItem] = []
    /** [items] A to Z. Sorted once per category: doing it on every redraw made big categories stutter. */
    private(set) var itemsAZ: [VodItem] = []
    private(set) var itemState: LoadState = .idle
    @ObservationIgnored private var cache: [String: [VodItem]] = [:]
    /** Every title of a login, loaded the first time Search needs it. */
    @ObservationIgnored private var everything: [String: [VodItem]] = [:]

    /** Changes when the lists are thrown away (playlists reloaded), so the screen loads them again. */
    private(set) var generation = 0

    init(shows: Bool) { self.shows = shows }

    func reset() {
        generation += 1
        sourceId = nil; categories = []; categoryState = .idle; pick = nil; items = []; itemsAZ = []; itemState = .idle
        cache = [:]; everything = [:]
    }

    func open(_ source: Source) async {
        if sourceId == source.id, categoryState == .ready { return }
        sourceId = source.id
        categoryState = .loading
        cache = [:]
        do {
            categories = try await XtreamClient(source).categories(shows: shows)
            categoryState = .ready
            let keep = pick == .favourites || pick == .continueWatching
            if !keep, let first = categories.first { await select(.category(first.id), source: source) }
        } catch {
            categories = []
            categoryState = .failed(describe(error))
        }
    }

    func select(_ p: Pick, source: Source?) async {
        pick = p
        guard case .category(let id) = p, let source else { return }
        let key = "\(source.id)|\(id)"
        if let c = cache[key] {
            await show(c)
            if pick == p { itemState = .ready }
            return
        }
        items = []
        itemsAZ = []
        itemState = .loading
        do {
            let list = try await XtreamClient(source).items(shows: shows, category: id)
            guard pick == p else { return }
            cache[key] = list
            await show(list)
            guard pick == p else { return }
            itemState = .ready
        } catch {
            guard pick == p else { return }
            itemState = .failed(describe(error))
        }
    }

    private func show(_ list: [VodItem]) async {
        let wanted = pick
        let sorted = await Task.detached(priority: .userInitiated) { VodSort.sorted(list) { $0.title } }.value
        guard pick == wanted else { return } // another category was chosen meanwhile
        items = list
        itemsAZ = sorted
    }

    func all(_ source: Source) async -> [VodItem] {
        if let e = everything[source.id] { return e }
        let list = (try? await XtreamClient(source).items(shows: shows, category: nil)) ?? []
        everything[source.id] = list
        return list
    }
}
