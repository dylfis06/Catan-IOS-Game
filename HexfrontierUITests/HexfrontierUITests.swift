import XCTest
import UIKit

final class HexfrontierUITests: XCTestCase {
    func testDevelopmentDescriptionsWrapAndNewKnightCannotPlay() {
        let app = scenario("-development-cards")
        XCTAssertTrue(app.buttons["Cards"].waitForExistence(timeout: 10))
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            app.buttons["Cards"].tap()
            for (kind, text) in [("knight", "Largest Army"), ("victoryPoint", "hidden victory point"),
                                 ("roadBuilding", "2 roads for free"), ("monopoly", "Every opponent"),
                                 ("plenty", "same resource twice")] {
                let description = app.staticTexts["description-" + kind]
                reveal(description, in: app)
                XCTAssertTrue(description.isHittable)
                XCTAssertTrue(description.label.contains(text))
                XCTAssertGreaterThan(description.frame.height, 0)
                XCTAssertLessThanOrEqual(description.frame.maxX, app.frame.maxX)
                if kind == "knight" {
                    XCTAssertFalse(app.buttons["play-knight"].isEnabled)
                    XCTAssertTrue(app.staticTexts["Purchased this turn"].exists)
                } else if kind != "victoryPoint" {
                    XCTAssertTrue(app.buttons["play-" + kind].isEnabled)
                }
            }
            screenshot(app, "Development descriptions \(orientation.rawValue)")
            app.buttons["Done"].tap()
        }
    }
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
        XCTAssertTrue(app.staticTexts["tradeMissing"].label.contains("1 Wood"))
        XCTAssertTrue(app.buttons["Decline"].isEnabled)
        XCTAssertTrue(app.buttons["Counteroffer"].exists)
        XCTAssertTrue(accept.isHittable)
        XCTAssertTrue(app.buttons["Decline"].isHittable)
        XCTAssertTrue(app.buttons["Counteroffer"].isHittable)
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(accept.isHittable)
        XCTAssertTrue(app.buttons["Decline"].isHittable)
        XCTAssertTrue(app.buttons["Counteroffer"].isHittable)
        screenshot(app, "Unaffordable trade")
    }
    func testDoneDismissesPendingTradeWithoutResolvingOrReopeningIt() {
        let app = scenario("-trade-unaffordable")
        XCTAssertTrue(app.buttons["acceptTrade"].waitForExistence(timeout: 10))
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["reviewDecision"].waitForExistence(timeout: 5))
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertFalse(app.buttons["acceptTrade"].exists)
        app.buttons["reviewDecision"].tap()
        XCTAssertTrue(app.buttons["acceptTrade"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["acceptTrade"].isEnabled)
        XCTAssertTrue(app.staticTexts["tradeMissing"].label.contains("1 Wood"))
        app.buttons["Done"].tap()
        app.buttons["Save and return to menu"].tap()
        app.buttons["Continue expedition"].tap()
        XCTAssertTrue(app.buttons["acceptTrade"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["acceptTrade"].isEnabled)
    }
    func testTradeQuantityControlsAlignInBothOrientations() {
        let app = scenario("-game-actions")
        XCTAssertTrue(app.buttons["Trade"].waitForExistence(timeout: 10))
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            app.buttons["Trade"].tap()
            var minusX: CGFloat?
            var plusX: CGFloat?
            for resource in ["wood", "brick", "wool", "wheat", "ore"] {
                let minus = app.buttons["minus-give-resource-\(resource)"]
                let plus = app.buttons["plus-give-resource-\(resource)"]
                reveal(plus, in: app)
                XCTAssertTrue(plus.isHittable)
                XCTAssertGreaterThanOrEqual(plus.frame.width, 44)
                XCTAssertGreaterThanOrEqual(minus.frame.height, 44)
                if let x = minusX { XCTAssertEqual(minus.frame.minX, x, accuracy: 1) }
                if let x = plusX { XCTAssertEqual(plus.frame.minX, x, accuracy: 1) }
                minusX = minus.frame.minX; plusX = plus.frame.minX
            }
            screenshot(app, "Aligned trade controls \(orientation.rawValue)")
            app.buttons["Done"].tap()
        }
    }
    func testNewGameCancelPreservesExistingSaveAndDoneValidatesSeed() {
        let app = scenario("-game-actions")
        XCTAssertTrue(app.buttons["Trade"].waitForExistence(timeout: 10))
        let hand = app.descendants(matching: .any)["hand-resource-wood"].firstMatch.label
        app.buttons["Save and return to menu"].tap()
        app.buttons["newGame"].tap()
        app.buttons["Replace and configure"].tap()
        XCTAssertTrue(app.buttons["startGame"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["startGame"].label, "Done")
        app.buttons["Cancel new game"].tap()
        app.buttons["Continue expedition"].tap()
        XCTAssertTrue(app.buttons["Trade"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.descendants(matching: .any)["hand-resource-wood"].firstMatch.label, hand)
        app.buttons["Save and return to menu"].tap()
        app.buttons["newGame"].tap()
        app.buttons["Replace and configure"].tap()
        let seed = app.textFields["Optional numeric seed"]
        reveal(seed, in: app)
        seed.tap(); seed.typeText("18446744073709551616")
        XCTAssertFalse(app.buttons["startGame"].isEnabled)
        seed.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 20))
        seed.typeText("42")
        XCTAssertTrue(app.buttons["startGame"].isEnabled)
        app.buttons["startGame"].tap()
        XCTAssertTrue(app.buttons["Save and return to menu"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["startGame"].exists)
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
            board.pinch(withScale: 1.2, velocity: 1)
            board.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .press(forDuration: 0.1, thenDragTo: board.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.52)))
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
    func testInlineEndTurnConfirmationAndSpeedSlider() {
        let app = scenario("-game-actions")
        let end = app.buttons["endTurn"]
        XCTAssertTrue(end.waitForExistence(timeout: 10))
        let original = end.frame
        end.tap()
        XCTAssertEqual(end.label, "Are you sure?")
        XCTAssertEqual(end.frame, original)
        XCTAssertEqual(app.alerts.count, 0)
        XCTAssertEqual(app.sheets.count, 0)
        screenshot(app, "Inline red end-turn confirmation")
        app.buttons["Game options"].tap(); app.buttons["Settings"].tap()
        let slider = app.sliders["playbackSpeed"]
        XCTAssertTrue(slider.waitForExistence(timeout: 5))
        for (position, label) in [(0.0, "Slow"), (1.0 / 3, "Normal"), (2.0 / 3, "Fast"), (1.0, "Instant")] {
            slider.adjust(toNormalizedSliderPosition: position)
            XCTAssertEqual(slider.value as? String, label)
        }
        screenshot(app, "Four playback speeds")
        app.buttons["Done"].tap()
        XCTAssertEqual(end.label, "End turn")
    }
    func testAllOfferHasOneTermsPanelAndSharedResourceArtwork() {
        let app = scenario("-trade-all-ready")
        XCTAssertTrue(app.buttons["chooseTrade1"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts.matching(identifier: "You Give").count, 1)
        XCTAssertEqual(app.staticTexts.matching(identifier: "You Receive").count, 1)
        screenshot(app, "Single All proposal")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["hand-resource-wool"].firstMatch.exists)
        XCTAssertTrue(app.descendants(matching: .any)["hand-resource-wheat"].firstMatch.exists)
        screenshot(app, "Simple wool and wheat hand artwork")
    }
    func testDiceProductionAnnouncementAndResourceDelta() {
        let app = scenario("-roll-production")
        XCTAssertTrue(app.buttons["rollDice"].waitForExistence(timeout: 10))
        app.buttons["rollDice"].tap()
        let banner = app.staticTexts["turnAnnouncement"]
        let result = expectation(for: NSPredicate { _, _ in banner.label.contains("Rolled") }, evaluatedWith: banner)
        wait(for: [result], timeout: 8)
        XCTAssertTrue(app.staticTexts["Dice: 2"].exists)
        let gains = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'hand-resource-' AND label CONTAINS 'change +1'"))
        XCTAssertGreaterThan(gains.count, 0)
        screenshot(app, "Producing green tokens and resource gains")
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.buttons["Save and return to menu"].isHittable)
        screenshot(app, "Rotate during production")
    }
    func testProductionCompletesAtEverySpeedWithoutSkippingHumanDecision() {
        for speed in 0...3 {
            let app = XCUIApplication()
            app.launchArguments = ["-ui-testing", "-roll-production", "-speed-\(speed)"]
            app.launch()
            XCTAssertTrue(app.buttons["rollDice"].waitForExistence(timeout: 10))
            app.buttons["rollDice"].tap()
            let end = app.buttons["endTurn"]
            let ready = expectation(for: NSPredicate { _, _ in end.exists && end.isEnabled }, evaluatedWith: end)
            wait(for: [ready], timeout: 25)
            XCTAssertTrue(app.staticTexts["Dice: 2"].exists)
            XCTAssertEqual(app.alerts.count, 0)
            screenshot(app, "Playback speed \(speed) completed")
            app.terminate()
        }
    }
    func testTradeEquationsClampQuantitiesWithoutSpending() {
        let app = scenario("-game-actions")
        XCTAssertTrue(app.buttons["Trade"].waitForExistence(timeout: 10))
        let hand = app.descendants(matching: .any)["hand-resource-wood"].firstMatch.label
        app.buttons["Trade"].tap()
        let plus = app.buttons["plus-give-resource-wood"]
        reveal(plus, in: app)
        let minus = app.buttons["minus-give-resource-wood"]
        let equation = app.staticTexts["equation-give-resource-wood"]
        XCTAssertFalse(minus.isEnabled)
        XCTAssertEqual(equation.label, "2")
        plus.tap()
        XCTAssertEqual(equation.label, "2 − 1 = 1")
        plus.tap()
        XCTAssertEqual(equation.label, "2 − 2 = 0")
        XCTAssertFalse(plus.isEnabled)
        minus.tap(); minus.tap()
        XCTAssertEqual(equation.label, "2")
        XCTAssertFalse(minus.isEnabled)
        let zero = app.buttons["plus-give-resource-ore"]
        reveal(zero, in: app)
        XCTAssertFalse(zero.isEnabled)
        let incoming = app.buttons["plus-receive-resource-ore"]
        reveal(incoming, in: app)
        incoming.tap(); incoming.tap()
        XCTAssertEqual(app.staticTexts["equation-receive-resource-ore"].label, "0 + 2 = 2")
        screenshot(app, "Live trade inventory equations")
        app.buttons["Done"].tap()
        XCTAssertEqual(app.descendants(matching: .any)["hand-resource-wood"].firstMatch.label, hand)
    }
    func testPlacementSelectionCancellationAndSetupRoad() {
        let app = scenario("-placement-setup")
        let confirm = app.buttons["confirmPlacement"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        XCTAssertFalse(confirm.isEnabled)
        app.buttons["Locations"].tap()
        let settlements = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Settlement at intersection'"))
        XCTAssertTrue(settlements.firstMatch.waitForExistence(timeout: 5))
        settlements.element(boundBy: 0).tap()
        XCTAssertTrue(confirm.isEnabled)
        app.buttons["Locations"].tap()
        XCTAssertTrue(settlements.firstMatch.waitForExistence(timeout: 5))
        settlements.element(boundBy: 1).tap()
        let board = app.descendants(matching: .any)["gameBoard"].firstMatch
        board.pinch(withScale: 1.2, velocity: 1)
        XCUIDevice.shared.orientation = .landscapeLeft
        screenshot(app, "Selected settlement after zoom and rotation")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["resumePlacement"].exists)
        XCTAssertFalse(confirm.exists)
        app.buttons["resumePlacement"].tap()
        XCTAssertFalse(confirm.isEnabled)
        app.buttons["Locations"].tap()
        XCTAssertTrue(settlements.firstMatch.waitForExistence(timeout: 5))
        settlements.firstMatch.tap()
        confirm.tap()
        let roadPrompt = app.staticTexts["Select a road"]
        XCTAssertTrue(roadPrompt.waitForExistence(timeout: 5))
        XCTAssertFalse(confirm.isEnabled)
        app.buttons["Locations"].tap()
        let roads = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Road on edge'"))
        XCTAssertTrue(roads.firstMatch.waitForExistence(timeout: 5))
        roads.firstMatch.tap()
        XCTAssertTrue(confirm.isEnabled)
        screenshot(app, "Selected setup road segment")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["resumePlacement"].exists)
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
