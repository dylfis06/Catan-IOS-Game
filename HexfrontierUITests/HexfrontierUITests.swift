import XCTest
import UIKit

final class HexfrontierUITests: XCTestCase {
    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
        super.tearDown()
    }
    private func scenario(_ argument: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", argument]
        app.launch()
        return app
    }
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<5 {
            if element.exists && element.isHittable { return }
            app.swipeUp()
        }
    }
    private func screenshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
    func testUnaffordableTradeDisablesAcceptanceAndExplainsMissingCards() {
        let app = scenario("-trade-unaffordable")
        let accept = app.buttons["acceptTrade"]
        XCTAssertTrue(accept.waitForExistence(timeout: 10))
        XCTAssertFalse(accept.isEnabled)
        XCTAssertTrue(app.staticTexts["tradeMissing"].label.contains("1 Lumber"))
        XCTAssertTrue(app.buttons["Decline"].isEnabled)
        XCTAssertTrue(app.buttons["Counteroffer"].exists)
        screenshot(app, "Unaffordable trade")
    }
    func testChooseOneBroadcastResponseThenResume() {
        let app = scenario("-trade-all-ready")
        let choose = app.buttons["chooseTrade1"]
        XCTAssertTrue(choose.waitForExistence(timeout: 10))
        reveal(choose, in: app)
        screenshot(app, "All trade responses")
        choose.tap()
        XCTAssertTrue(app.buttons["Trade"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["chooseTrade2"].exists)
        app.buttons["Save and return to menu"].tap()
        app.buttons["Continue expedition"].tap()
        XCTAssertTrue(app.buttons["Trade"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["chooseTrade2"].exists)
    }
    func testBoardLayoutAndTradeDefaultInBothOrientations() {
        let app = scenario("-game-actions")
        XCTAssertTrue(app.buttons["Trade"].waitForExistence(timeout: 10))
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            let board = app.descendants(matching: .any)["gameBoard"].firstMatch
            XCTAssertTrue(board.waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["Trade"].isHittable)
            XCTAssertTrue(app.buttons["End turn"].isHittable)
            let original = board.frame
            screenshot(app, orientation == .portrait ? "Board portrait" : "Board landscape")
            app.buttons["Trade"].tap()
            let recipient = app.buttons["tradeRecipient"]
            reveal(recipient, in: app)
            XCTAssertTrue(recipient.exists)
            XCTAssertTrue(recipient.label.contains("All") || (recipient.value as? String)?.contains("All") == true)
            app.buttons["Done"].tap()
            let restored = expectation(for: NSPredicate { _, _ in
                abs(board.frame.width - original.width) < 1 && abs(board.frame.height - original.height) < 1
            }, evaluatedWith: board)
            wait(for: [restored], timeout: 5)
        }
    }
    func testLaunchAndConfigureExpedition() {
        let app = XCUIApplication()
        app.launchArguments += ["-ui-testing"]
        app.launch()
        XCTAssertTrue(app.buttons["newGame"].waitForExistence(timeout: 10))
        app.buttons["newGame"].tap()
        let replace = app.buttons["Replace and configure"]
        if replace.waitForExistence(timeout: 2) { replace.tap() }
        XCTAssertTrue(app.buttons["startGame"].waitForExistence(timeout: 5))
        app.buttons["startGame"].tap()
        XCTAssertTrue(app.buttons["Save and return to menu"].waitForExistence(timeout: 10))
        app.buttons["Save and return to menu"].tap()
        XCTAssertTrue(app.buttons["Continue expedition"].waitForExistence(timeout: 5))
    }
}
