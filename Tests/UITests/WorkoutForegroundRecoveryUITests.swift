import XCTest

final class WorkoutForegroundRecoveryUITests: XCTestCase {
    func testCountdownExpiresWhileAppIsBackgrounded() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()

        let mode = app.staticTexts["FOR TIME"].firstMatch
        XCTAssertTrue(mode.waitForExistence(timeout: 5))
        mode.tap()
        let start = app.buttons["Start Workout"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        XCTAssertTrue(app.buttons["Skip countdown and start workout"].waitForExistence(timeout: 3))

        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5)
                      || app.state == .runningBackgroundSuspended)
        Thread.sleep(forTimeInterval: 15)
        app.activate()

        let elapsedTime = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Elapsed Time: ")
        ).firstMatch
        XCTAssertTrue(elapsedTime.waitForExistence(timeout: 3))
        let seconds = elapsedTime.label.split(separator: ":").last.flatMap { Int($0) }
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(seconds), 4)

        app.buttons["Pause workout"].tap()
        app.buttons["endWorkoutEarly"].tap()
        let done = app.buttons["Finish and return to home"]
        XCTAssertTrue(done.waitForExistence(timeout: 9))
        done.tap()
    }
}
