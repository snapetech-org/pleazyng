import Foundation
import StoreKit
import StoreKitTest
import XCTest

final class PleazyngAppleTipLocalTestUITests: XCTestCase {
    private let expectedTips: [(productID: String, displayPrice: String)] = [
        ("pleazyng_developer_tip_small", "$1.99"),
        ("pleazyng_developer_tip_medium", "$4.99"),
        ("pleazyng_developer_tip_large", "$9.99")
    ]

    @available(iOS 17.0, *)
    func testAllThreeConsumableTipsUseLocalStoreKit() async throws {
        let session = try makeLocalTestSession()
        let queriedProducts = try await queryProducts()
        let purchaseTransactions = try await purchaseTips(in: session)
        let allLocalTestTransactions = completedTransactionRecords(in: session)
        try attachRecord(
            queriedProducts: queriedProducts,
            purchaseTransactions: purchaseTransactions,
            allLocalTestTransactions: allLocalTestTransactions
        )
    }

    @available(iOS 17.0, *)
    private func makeLocalTestSession() throws -> SKTestSession {
        let configurationURL = try XCTUnwrap(
            Bundle(for: PleazyngAppleTipLocalTestUITests.self).url(
                forResource: "pleazyng-tips-localtest",
                withExtension: "storekit"
            ),
            "The dedicated local tip StoreKit configuration was not bundled with the test runner"
        )
        let session = try SKTestSession(contentsOf: configurationURL)
        session.resetToDefaultState()
        session.storefront = "USA"
        session.locale = Locale(identifier: "en_US")
        session.disableDialogs = true
        session.clearTransactions()
        XCTAssertTrue(session.allTransactions().isEmpty, "The LOCALTEST tip session must start empty")
        return session
    }

    @available(iOS 17.0, *)
    private func queryProducts() async throws -> [[String: String]] {
        let productIDs = expectedTips.map(\.productID)
        let products = try await Product.products(for: productIDs)
        XCTAssertEqual(Set(products.map(\.id)), Set(productIDs), "StoreKit did not return all three configured tips")
        let productsByID = Dictionary(uniqueKeysWithValues: products.map { ($0.id, $0) })
        var queriedProducts: [[String: String]] = []
        for tip in expectedTips {
            let product = try XCTUnwrap(productsByID[tip.productID])
            XCTAssertEqual(product.type, .consumable, "\(tip.productID) must be consumable")
            XCTAssertEqual(product.displayPrice, tip.displayPrice, "\(tip.productID) has the wrong USA LOCALTEST price")
            queriedProducts.append([
                "productID": product.id,
                "productType": "consumable",
                "displayPrice": product.displayPrice
            ])
        }
        return queriedProducts
    }

    @available(iOS 17.0, *)
    private func purchaseTips(in session: SKTestSession) async throws -> [[String: String]] {
        var purchaseTransactions: [[String: String]] = []
        for tip in expectedTips {
            let transaction = try await session.buyProduct(identifier: tip.productID)
            XCTAssertEqual(transaction.productID, tip.productID)
            XCTAssertEqual(transaction.productType, .consumable)
            purchaseTransactions.append([
                "productID": transaction.productID,
                "productType": "consumable",
                "state": "purchased",
                "transactionID": String(transaction.id)
            ])
        }
        return purchaseTransactions
    }

    @available(iOS 17.0, *)
    private func completedTransactionRecords(in session: SKTestSession) -> [[String: String]] {
        let sessionTransactions = session.allTransactions()
        XCTAssertEqual(
            sessionTransactions.count,
            expectedTips.count,
            "Expected one completed local transaction per tip"
        )
        XCTAssertEqual(
            Set(sessionTransactions.map(\.productIdentifier)),
            Set(expectedTips.map(\.productID))
        )
        XCTAssertTrue(sessionTransactions.allSatisfy { $0.state == .purchased })
        return sessionTransactions.map { item in
            [
                "productID": item.productIdentifier,
                "state": item.state == .purchased ? "purchased" : "other"
            ]
        }
    }

    private func attachRecord(
        queriedProducts: [[String: String]],
        purchaseTransactions: [[String: String]],
        allLocalTestTransactions: [[String: String]]
    ) throws {
        let record: [String: Any] = [
            "environment": "LOCALTEST",
            "qualification": "Xcode StoreKitTest local catalog and transaction creation only. This does not qualify " +
                "the Pleazyng purchase UI, App Store Sandbox transactions, or the Cloudflare Worker verifier.",
            "queriedProducts": queriedProducts,
            "createdTransactions": purchaseTransactions,
            "allLocalTestTransactions": allLocalTestTransactions,
            "appUIFlowTested": false,
            "workerVerificationTested": false
        ]
        let data = try JSONSerialization.data(withJSONObject: record, options: [.sortedKeys])
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = "pleazyng-tip-storekit-localtest-record"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
