import XCTest

final class WorkoutRepeatUITests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    func testRepeatTwiceStartsFreshSessions() {
        let app = XCUIApplication()
        app.launch()
        startForTime(in: app)
        for _ in 0..<2 {
            endWorkout(in: app)
            app.buttons["Repeat this workout"].tap()
            skipCountdown(in: app)
        }
        endWorkout(in: app)
        finishAndReturnHome(in: app)
    }

    func testRepeatAfterRecoveryStartsFreshSession() {
        let app = XCUIApplication()
        app.launch()
        startForTime(in: app)
        app.buttons["Pause workout"].tap()
        XCTAssertTrue(app.buttons["Resume workout"].waitForExistence(timeout: 5))
        app.terminate()
        app.launch()

        let restore = app.alerts["Resume Workout?"]
        XCTAssertTrue(restore.waitForExistence(timeout: 5))
        restore.buttons["Resume"].tap()
        let resume = app.buttons["Resume workout"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        resume.tap()

        endWorkout(in: app)
        app.buttons["Repeat this workout"].tap()
        skipCountdown(in: app)
        endWorkout(in: app)
        finishAndReturnHome(in: app)
    }

    private func finishAndReturnHome(in app: XCUIApplication) {
        app.buttons["Finish and return to home"].tap()
        XCTAssertTrue(app.staticTexts["FOR TIME"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["endWorkoutEarly"].exists)
        XCTAssertFalse(app.buttons["Repeat this workout"].exists)
    }

    private func startForTime(in app: XCUIApplication) {
        let mode = app.staticTexts["FOR TIME"].firstMatch
        XCTAssertTrue(mode.waitForExistence(timeout: 5))
        mode.tap()
        let start = app.buttons["Start Workout"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        skipCountdown(in: app)
    }

    private func skipCountdown(in app: XCUIApplication) {
        let skip = app.buttons["Skip countdown and start workout"]
        XCTAssertTrue(skip.waitForExistence(timeout: 5), "Each repeat should enter a fresh countdown")
        skip.tap()
        XCTAssertTrue(app.buttons["Pause workout"].waitForExistence(timeout: 5))
    }

    private func endWorkout(in app: XCUIApplication) {
        let end = app.buttons["endWorkoutEarly"]
        XCTAssertTrue(end.waitForExistence(timeout: 5))
        end.tap()
        XCTAssertTrue(app.buttons["Repeat this workout"].waitForExistence(timeout: 5))
    }
}
