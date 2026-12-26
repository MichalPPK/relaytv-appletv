import StoreKitTest
import XCTest
@testable import RelayMobile

/** Buys the tips against Config/PRXRelayTV.storekit, Apple's local test store. No money, no account. */
@MainActor final class TipJarTests: XCTestCase {
    func testTipsLoadAndCanBeBought() async throws {
        let session = try SKTestSession(configurationFileNamed: "PRXRelayTV")
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        let jar = TipJar()
        // The test store can take a moment to pick up the configuration.
        for _ in 0..<5 where jar.phase != .ready {
            await jar.load()
            if jar.phase != .ready { try await Task.sleep(nanoseconds: 2_000_000_000) }
        }
        XCTAssertEqual(jar.phase, .ready)
        XCTAssertEqual(jar.products.map(\.id), TipJar.productIds)
        XCTAssertTrue(jar.products.allSatisfy { $0.type == .consumable })
        await jar.buy(try XCTUnwrap(jar.products.first)) { try await $0.purchase() }
        XCTAssertTrue(jar.hasTipped)
        XCTAssertNotNil(jar.note)
        XCTAssertNil(jar.buying)
    }
}
