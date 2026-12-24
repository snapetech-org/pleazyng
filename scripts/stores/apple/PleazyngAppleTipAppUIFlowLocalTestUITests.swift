import Foundation
import StoreKit
import StoreKitTest
import XCTest

final class PleazyngAppleTipAppUIFlowLocalTestUITests: XCTestCase {
  private let appBundleID = "org.snapetech.pleazyng"
  private let trialProductID = "pleazyng_7_day_trial"
  private let lifetimeProductID = "pleazyng_lifetime_unlock"
  private let smallTipProductID = "pleazyng_developer_tip_small"
  private let retryNotice = "The store purchase could not be confirmed yet. Retry confirmation before buying again."
  private let thankYouNotice = "Thank you for supporting Pleazyng."

  @available(iOS 17.0, *)
  func testSupportPleazyngShowsTipsAndKeepsLocalTransactionUnverified() throws {
    let session = try makeLocalTestSession()
    let app = XCUIApplication(bundleIdentifier: appBundleID)
    app.launch()
    defer { app.terminate() }

    let trialButton = app.buttons["Start my 31-day free trial"]
    XCTAssertTrue(trialButton.waitForExistence(timeout: 90), "The app did not load its local trial offer")
    trialButton.tap()
    let useFilesButton = app.buttons["Use files and books"]
    XCTAssertTrue(
      useFilesButton.waitForExistence(timeout: 90),
      "The real app trial action did not open the app"
    )
    XCTAssertEqual(
      session.allTransactions().filter { $0.productIdentifier == trialProductID }.count,
      1,
      "The real trial button must create one local trial transaction"
    )
    XCTAssertFalse(
      session.allTransactions().contains { $0.productIdentifier == lifetimeProductID },
      "The UI flow must not create a lifetime purchase"
    )
    useFilesButton.tap()

    openSupportPleazyng(in: app)
    let tipOffers = [
      (title: "Small Tip", price: "$1.99"),
      (title: "Medium Tip", price: "$4.99"),
      (title: "Large Tip", price: "$9.99")
    ]
    for offer in tipOffers {
      let button = tipButton(in: app, title: offer.title, price: offer.price)
      XCTAssertTrue(
        button.waitForExistence(timeout: 60),
        "Support Pleazyng did not show the LOCALTEST offer \(offer.title) at \(offer.price)"
      )
    }
    attachScreenshot(named: "pleazyng-tip-offers-app-ui-localtest")

    tipButton(in: app, title: "Small Tip", price: "$1.99").tap()
    let retry = app.staticTexts[retryNotice]
    XCTAssertTrue(
      retry.waitForExistence(timeout: 60),
      "The app must keep a LOCALTEST tip pending when the sandbox Worker cannot confirm its transaction"
    )
    XCTAssertFalse(app.staticTexts[thankYouNotice].exists, "A local transaction must not show a verified tip success")

    let localTipTransactions = session.allTransactions().filter {
      $0.productIdentifier == smallTipProductID
    }
    XCTAssertEqual(localTipTransactions.count, 1, "The real app tip action must create one local consumable")
    XCTAssertEqual(localTipTransactions.first?.state, .purchased)
    attachScreenshot(named: "pleazyng-tip-unverified-app-ui-localtest")

    let record: [String: Any] = [
      "environment": "LOCALTEST",
      "qualification": "Actual Pleazyng app UI and local StoreKit behavior. The Worker does not confirm "
        + "an Xcode-local transaction; this does not qualify App Store Sandbox server verification.",
      "appUIFlowTested": true,
      "workerVerificationTested": false,
      "workerVerificationConfirmed": false,
      "retryNoticeShown": retry.exists,
      "thankYouMessageShown": app.staticTexts[thankYouNotice].exists,
      "trialTransactionCreatedByAppUI": true,
      "tipTransactionCreatedByAppUI": true,
      "visibleTipOffers": tipOffers.map { ["title": $0.title, "price": $0.price] },
      "localTransactions": session.allTransactions().map { transaction in
        [
          "productID": transaction.productIdentifier,
          "state": transaction.state == .purchased ? "purchased" : "other",
          "transactionID": String(transaction.identifier)
        ]
      }
    ]
    attachRecord(record)
  }
}

private extension PleazyngAppleTipAppUIFlowLocalTestUITests {
  func makeLocalTestSession() throws -> SKTestSession {
    let configurationURL = try XCTUnwrap(
      Bundle(for: PleazyngAppleTipAppUIFlowLocalTestUITests.self).url(
        forResource: "pleazyng-billing-ui-localtest",
        withExtension: "storekit"
      ),
      "The five-product billing UI StoreKit configuration was not bundled"
    )
    let session = try SKTestSession(contentsOf: configurationURL)
    session.resetToDefaultState()
    session.storefront = "USA"
    session.locale = Locale(identifier: "en_US")
    session.disableDialogs = true
    session.clearTransactions()
    XCTAssertTrue(session.allTransactions().isEmpty, "The UI StoreKit session must start without transactions")
    return session
  }

  func openSupportPleazyng(in app: XCUIApplication) {
    let homeTab = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Home")).firstMatch
    XCTAssertTrue(homeTab.waitForExistence(timeout: 30), "The Home navigation action was not available")
    homeTab.tap()

    let profilesMenu = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Profiles")).firstMatch
    XCTAssertTrue(profilesMenu.waitForExistence(timeout: 30), "The Profiles menu was not available")
    profilesMenu.tap()

    let settingsItem = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Settings")).firstMatch
    XCTAssertTrue(settingsItem.waitForExistence(timeout: 30), "The Settings action was not available")
    settingsItem.tap()

    let supportTile = app.descendants(matching: .any).matching(
      NSPredicate(format: "label CONTAINS[c] %@", "Support Pleazyng")
    ).firstMatch
    XCTAssertTrue(supportTile.waitForExistence(timeout: 60), "The Worker-enabled Support Pleazyng tile was not shown")
    tapWhenHittable(supportTile, in: app)

    XCTAssertTrue(
      app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "Support Pleazyng"))
        .firstMatch.waitForExistence(timeout: 30),
      "The Support Pleazyng sheet did not open"
    )
  }

  func tipButton(in app: XCUIApplication, title: String, price: String) -> XCUIElement {
    app.buttons.matching(
      NSPredicate(format: "label CONTAINS[c] %@ AND label CONTAINS %@", title, price)
    ).firstMatch
  }

  func tapWhenHittable(_ element: XCUIElement, in app: XCUIApplication) {
    for _ in 0..<6 {
      if element.isHittable {
        element.tap()
        return
      }
      app.swipeUp()
    }
    XCTAssertTrue(element.isHittable, "The Support Pleazyng tile was not reachable")
    element.tap()
  }

  func attachScreenshot(named name: String) {
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  func attachRecord(_ record: [String: Any]) {
    guard let data = try? JSONSerialization.data(withJSONObject: record, options: [.sortedKeys]) else {
      XCTFail("The Apple tip app UI record was not valid JSON")
      return
    }
    let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
    attachment.name = "pleazyng-tip-app-ui-localtest-record"
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
