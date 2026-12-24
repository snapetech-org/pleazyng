import Foundation
import StoreKit
import StoreKitTest
import XCTest

final class TipAppUILocalTestUITests: XCTestCase {
  private let appBundleID = "org.snapetech.pleazyng"
  private let trialProductID = "pleazyng_7_day_trial"
  private let lifetimeProductID = "pleazyng_lifetime_unlock"
  private let smallTipProductID = "pleazyng_developer_tip_small"
  private let retryNotice = "The store purchase could not be confirmed yet. Retry confirmation before buying again."
  private let thankYouNotice = "Thank you for supporting Pleazyng."
  private let lifetimeTitle = "Pleazyng unlocked for life"
  private let tipOffers = [
    (title: "Small Tip", price: "$1.99"),
    (title: "Medium Tip", price: "$4.99"),
    (title: "Large Tip", price: "$9.99")
  ]

  @available(iOS 17.0, *)
  func testSupportPleazyngShowsTipsAndKeepsLocalTransactionUnverified() throws {
    try runTipPurchase(
      productID: smallTipProductID,
      title: "Small Tip",
      price: "$1.99",
      recordName: "pleazyng-tip-app-ui-localtest-record"
    )
  }

  @available(iOS 17.0, *)
  func testMediumTipPurchaseUsesLocalStoreKit() throws {
    try runTipPurchase(
      productID: "pleazyng_developer_tip_medium",
      title: "Medium Tip",
      price: "$4.99",
      recordName: "pleazyng-tip-medium-app-ui-localtest-record"
    )
  }

  @available(iOS 17.0, *)
  func testLargeTipPurchaseUsesLocalStoreKit() throws {
    try runTipPurchase(
      productID: "pleazyng_developer_tip_large",
      title: "Large Tip",
      price: "$9.99",
      recordName: "pleazyng-tip-large-app-ui-localtest-record"
    )
  }

  @available(iOS 17.0, *)
  func testLifetimeUnlockPurchaseUsesLocalStoreKit() throws {
    let session = try makeLocalTestSession()
    let app = XCUIApplication(bundleIdentifier: appBundleID)
    app.launch()
    defer { app.terminate() }

    performTrialAndOpenHome(in: app, session: session)
    openSupportPleazyng(in: app)
    purchaseLifetimeUnlock(in: app, session: session)
    attachRecord(makeLifetimeRecord(session: session, app: app), name: "pleazyng-lifetime-app-ui-localtest-record")
  }
}

private extension TipAppUILocalTestUITests {
  @available(iOS 17.0, *)
  func runTipPurchase(productID: String, title: String, price: String, recordName: String) throws {
    let session = try makeLocalTestSession()
    let app = XCUIApplication(bundleIdentifier: appBundleID)
    app.launch()
    defer { app.terminate() }

    performTrialAndOpenHome(in: app, session: session)
    openSupportPleazyng(in: app)
    let record = verifyTipOffersAndPurchase(in: app, session: session, productID: productID, title: title, price: price)
    attachRecord(record, name: recordName)
  }

  func makeLocalTestSession() throws -> SKTestSession {
    let configurationURL = try XCTUnwrap(
      Bundle(for: TipAppUILocalTestUITests.self).url(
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

  func performTrialAndOpenHome(in app: XCUIApplication, session: SKTestSession) {
    let trialButton = app.buttons["Start my 31-day free trial"]
    XCTAssertTrue(trialButton.waitForExistence(timeout: 90), "The app did not load its local trial offer")
    trialButton.tap()

    let useFilesButton = app.buttons["Use files and books"]
    XCTAssertTrue(
      useFilesButton.waitForExistence(timeout: 90),
      "The real app trial action did not open the app"
    )
    let transactions = session.allTransactions()
    XCTAssertEqual(
      transactions.filter { $0.productIdentifier == trialProductID }.count,
      1,
      "The real trial button must create one local trial transaction"
    )
    XCTAssertFalse(
      transactions.contains { $0.productIdentifier == lifetimeProductID },
      "The UI flow must not create a lifetime purchase"
    )
    useFilesButton.tap()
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
    XCTAssertTrue(supportTile.waitForExistence(timeout: 60), "The Support Pleazyng tile was not shown")
    tapWhenHittable(supportTile, in: app)

    let supportTitle = app.staticTexts.matching(
      NSPredicate(format: "label CONTAINS[c] %@", "Support Pleazyng")
    ).firstMatch
    XCTAssertTrue(supportTitle.waitForExistence(timeout: 30), "The Support Pleazyng sheet did not open")
  }

  func verifyTipOffersAndPurchase(
    in app: XCUIApplication,
    session: SKTestSession,
    productID: String,
    title: String,
    price: String
  ) -> [String: Any] {
    for offer in tipOffers {
      let button = tipButton(in: app, title: offer.title, price: offer.price)
      XCTAssertTrue(
        button.waitForExistence(timeout: 60),
        "Support Pleazyng did not show LOCALTEST offer \(offer.title) at \(offer.price)"
      )
    }
    attachScreenshot(named: "pleazyng-tip-offers-app-ui-localtest")

    tipButton(in: app, title: title, price: price).tap()
    let retry = app.staticTexts[retryNotice]
    XCTAssertTrue(
      retry.waitForExistence(timeout: 60),
      "The app must keep a LOCALTEST tip pending when the sandbox Worker cannot confirm it"
    )
    XCTAssertFalse(app.staticTexts[thankYouNotice].exists, "A local transaction must not show verified tip success")

    let localTips = session.allTransactions().filter { $0.productIdentifier == productID }
    XCTAssertEqual(localTips.count, 1, "The real app tip action must create one local consumable")
    XCTAssertEqual(localTips.first?.state, .purchased)
    attachScreenshot(named: "pleazyng-tip-unverified-app-ui-localtest")
    return makeTipRecord(
      session: session,
      app: app,
      retry: retry,
      offer: (title: title, price: price),
      productID: productID
    )
  }

  func purchaseLifetimeUnlock(in app: XCUIApplication, session: SKTestSession) {
    let buyButton = app.buttons.matching(
      NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "Unlock every feature for", "$2.99")
    ).firstMatch
    XCTAssertTrue(buyButton.waitForExistence(timeout: 90), "The lifetime offer did not load at $2.99")
    for _ in 0..<6 {
      if buyButton.isHittable { break }
      app.swipeDown()
    }
    XCTAssertTrue(buyButton.isHittable, "The lifetime offer was not reachable in Support Pleazyng")
    buyButton.tap()

    let unlocked = app.staticTexts[lifetimeTitle]
    XCTAssertTrue(unlocked.waitForExistence(timeout: 90), "The local lifetime purchase did not unlock Pleazyng")
    let purchases = session.allTransactions().filter { $0.productIdentifier == lifetimeProductID }
    XCTAssertEqual(purchases.count, 1, "The lifetime purchase action must create one local non-consumable")
    XCTAssertEqual(purchases.first?.state, .purchased)
    attachScreenshot(named: "pleazyng-lifetime-unlocked-app-ui-localtest")
  }

  func makeTipRecord(
    session: SKTestSession,
    app: XCUIApplication,
    retry: XCUIElement,
    offer: (title: String, price: String),
    productID: String
  ) -> [String: Any] {
    [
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
      "tipProductID": productID,
      "tipOfferTitle": offer.title,
      "tipOfferPrice": offer.price,
      "visibleTipOffers": tipOffers.map { ["title": $0.title, "price": $0.price] },
      "localTransactions": session.allTransactions().map { transaction in
        [
          "productID": transaction.productIdentifier,
          "state": transaction.state == .purchased ? "purchased" : "other",
          "transactionID": String(transaction.identifier)
        ]
      }
    ]
  }

  func makeLifetimeRecord(session: SKTestSession, app: XCUIApplication) -> [String: Any] {
    [
      "environment": "LOCALTEST",
      "qualification": "Actual Pleazyng trial and lifetime app UI with Xcode-local StoreKit. The local transaction "
        + "does not qualify App Store Sandbox server verification or cross-device restore.",
      "appUIFlowTested": true,
      "workerVerificationTested": false,
      "workerVerificationConfirmed": false,
      "trialTransactionCreatedByAppUI": true,
      "lifetimeUnlockTransactionCreatedByAppUI": true,
      "lifetimeUnlockedInAppUI": app.staticTexts[lifetimeTitle].exists,
      "localTransactions": session.allTransactions().map { transaction in
        [
          "productID": transaction.productIdentifier,
          "state": transaction.state == .purchased ? "purchased" : "other",
          "transactionID": String(transaction.identifier)
        ]
      }
    ]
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

  func attachRecord(_ record: [String: Any], name: String = "pleazyng-tip-app-ui-localtest-record") {
    guard let data = try? JSONSerialization.data(withJSONObject: record, options: [.sortedKeys]) else {
      XCTFail("The Apple tip app UI record was not valid JSON")
      return
    }
    let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
