import Observation
import StoreKit

/**
 * Optional tips, sold as consumable In-App Purchases. They unlock nothing: every feature is already free.
 * The same three products are set up in App Store Connect (see APPSTORE.md) and in Config/PRXRelayTV.storekit for testing.
 */
@MainActor
@Observable
final class TipJar {
    nonisolated static let productIds = ["win.pawel.relaytv.tip.small", "win.pawel.relaytv.tip.medium", "win.pawel.relaytv.tip.large"]

    enum Phase: Equatable { case idle, loading, ready, unavailable }

    private(set) var phase: Phase = .idle
    /** Cheapest first. */
    private(set) var products: [Product] = []
    private(set) var buying: String?
    private(set) var note: String?
    /** Someone on this device has tipped, so the screen says thank you. */
    private(set) var hasTipped = UserDefaults.standard.bool(forKey: "hasTipped")
    @ObservationIgnored private var updates: Task<Void, Never>?

    /** Finishes purchases that complete outside the buy button, such as Ask to Buy. Called once when the app starts. */
    func listen() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await result in Transaction.updates { await self?.finish(result) }
        }
    }

    func load() async {
        guard phase != .loading, products.isEmpty else { return }
        phase = .loading
        let found = (try? await Product.products(for: Self.productIds)) ?? []
        products = found.sorted { $0.price < $1.price }
        phase = products.isEmpty ? .unavailable : .ready
    }

    /** [purchase] is SwiftUI's purchase action, so the confirmation opens in the right window. */
    func buy(_ product: Product, with purchase: (Product) async throws -> Product.PurchaseResult) async {
        guard buying == nil else { return }
        buying = product.id
        note = nil
        defer { buying = nil }
        do {
            switch try await purchase(product) {
            case .success(let result): await finish(result)
            case .pending: note = "Waiting for approval. Thank you!"
            case .userCancelled: break
            @unknown default: break
            }
        } catch {
            note = "The App Store could not complete that. You were not charged."
        }
    }

    private func finish(_ result: VerificationResult<Transaction>) async {
        // An unverified transaction is left alone: it was not signed by the App Store.
        guard case .verified(let transaction) = result else { note = "The App Store could not confirm that purchase."; return }
        await transaction.finish()
        guard transaction.revocationDate == nil else { return }
        hasTipped = true
        UserDefaults.standard.set(true, forKey: "hasTipped")
        note = "Thank you! Your tip helps keep PRX RelayTV going."
    }
}
