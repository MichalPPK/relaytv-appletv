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
        await jar.load()
        XCTAssertEqual(jar.phase, .ready)
        XCTAssertEqual(jar.products.map(\.id), TipJar.productIds)
        XCTAssertTrue(jar.products.allSatisfy { $0.type == .consumable })
        await jar.buy(try XCTUnwrap(jar.products.first)) { try await $0.purchase() }
        XCTAssertTrue(jar.hasTipped)
        XCTAssertNotNil(jar.note)
        XCTAssertNil(jar.buying)
    }
}
