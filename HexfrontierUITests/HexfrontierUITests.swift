import XCTest

final class HexfrontierUITests: XCTestCase {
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
