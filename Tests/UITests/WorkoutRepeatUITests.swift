import XCTest

final class WorkoutRepeatUITests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    func testHomeCardsAdaptAfterRotation() {
        let app = XCUIApplication()
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        // Mask leftover simulator recovery data for this Home-only launch.
        app.launchArguments += ["-com.workoutTimer.activeWorkoutState", "none"]
        app.launch()
        let titles = ["FOR TIME", "AMRAP", "EMOM"].map { app.staticTexts[$0].firstMatch }
        XCTAssertTrue(titles[0].waitForExistence(timeout: 8))
        for orientation in [UIDeviceOrientation.landscapeLeft, .portrait, .landscapeRight] {
            XCUIDevice.shared.orientation = orientation
            let wide = orientation.isLandscape
            expectation(for: NSPredicate { _, _ in
                (app.frame.width > app.frame.height) == wide
            }, evaluatedWith: app)
            waitForExpectations(timeout: 5)
            XCTAssertFalse(app.staticTexts["Tap to configure a timer"].exists)
            for title in titles {
                XCTAssertTrue(title.isHittable)
                XCTAssertLessThan(title.frame.height, 40, "Workout names should occupy one line")
            }
            // Three 305-point cards, two gaps and both outer margins.
            if app.frame.width >= 1023 {
                XCTAssertEqual(titles[0].frame.midY, titles[2].frame.midY, accuracy: 2)
            } else {
                XCTAssertGreaterThan(titles[2].frame.midY, titles[0].frame.midY)
            }
            attachScreenshot("Home-\(orientation.rawValue)")
        }
    }

    func testRepeatTwiceStartsFreshSessions() {
        let app = XCUIApplication()
        // Start from the default one-set configuration regardless of earlier workouts.
        app.launchArguments += ["-LastUsedConfig.FT", "default"]
        app.launch()
        startForTime(in: app)
        attachScreenshot("Running final set")
        app.buttons["Finish Workout"].tap()
        let undo = app.buttons["Oops, I’m not done"]
        XCTAssertTrue(undo.waitForExistence(timeout: 3))
        let confirm = app.buttons["I’m really done"]
        XCTAssertEqual(undo.frame.width, confirm.frame.width, accuracy: 2)
        XCTAssertTrue(undo.isHittable)
        attachScreenshot("Provisional workout finish")
        undo.tap()
        XCTAssertTrue(app.buttons["Finish Workout"].waitForExistence(timeout: 3))
        for attempt in 0..<2 {
            if attempt == 0 {
                app.buttons["Finish Workout"].tap()
                expectation(for: NSPredicate(format: "enabled == true AND exists == true"), evaluatedWith: confirm)
                waitForExpectations(timeout: 3)
                confirm.tap()
                XCTAssertTrue(app.buttons["Repeat this workout"].waitForExistence(timeout: 3))
            } else {
                endWorkout(in: app)
            }
            XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Set 1, ")).firstMatch.exists)
            app.buttons["Repeat this workout"].tap()
            skipCountdown(in: app)
        }
        endWorkout(in: app)
        finishAndReturnHome(in: app)
    }

    func testRepeatAfterRecoveryStartsFreshSession() {
        let app = XCUIApplication()
        // Start from the default one-set configuration regardless of earlier workouts.
        app.launchArguments += ["-LastUsedConfig.FT", "default"]
        app.launchArguments += ["-com.rxtimer.settings.defaultPerformance", "NO"]
        app.launch()
        startForTime(in: app)
        app.buttons["Show details"].tap()
        app.buttons["Pause workout"].tap()
        XCTAssertTrue(app.buttons["Resume from clock"].waitForExistence(timeout: 5))
        app.terminate()
        app.launch()

        let restore = app.alerts["Resume Workout?"]
        XCTAssertTrue(restore.waitForExistence(timeout: 5))
        restore.buttons["Resume"].tap()
        let resume = app.buttons["Resume from clock"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Hide details"].exists)
        resume.tap()

        endWorkout(in: app)
        app.buttons["Repeat this workout"].tap()
        skipCountdown(in: app)
        XCTAssertTrue(app.buttons["Show details"].exists)
        endWorkout(in: app)
        finishAndReturnHome(in: app)
    }

    func testRoundConfirmationKeepsClockAndActionsInPlace() {
        let app = XCUIApplication()
        app.launchArguments += ["-LastUsedConfig.FT", "default", "-com.rxtimer.settings.defaultPerformance", "NO"]
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        app.launch()
        startForTime(in: app)
        let round = app.buttons["Tap to complete round 1"]
        let clock = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Elapsed Time: ")).firstMatch
        let undo = app.buttons["Undo"]
        let splitMetric = app.descendants(matching: .any)["lastRoundSplit"]
        let delta = app.descendants(matching: .any)["confirmationDelta"]
        let before = clock.frame
        let logFrame = round.frame
        let finishFrame = app.buttons["Finish Workout"].frame
        round.tap()
        XCTAssertTrue(undo.waitForExistence(timeout: 2))
        XCTAssertFalse(delta.exists)
        XCTAssertFalse(splitMetric.exists)
        XCTAssertEqual(clock.frame.midY, before.midY, accuracy: 1)
        XCTAssertEqual(clock.frame.height, before.height, accuracy: 1)
        XCTAssertEqual(app.buttons["Tap to complete round 2"].frame, logFrame)
        XCTAssertEqual(app.buttons["Finish Workout"].frame, finishFrame)
        XCTAssertTrue(splitMetric.waitForExistence(timeout: 7))
        XCTAssertFalse(undo.exists)
        XCTAssertEqual(clock.frame.midY, before.midY, accuracy: 1)
        XCTAssertEqual(app.buttons["Finish Workout"].frame, finishFrame)
        app.buttons["Show details"].tap()
        XCTAssertGreaterThan(clock.frame.width, app.frame.width * 0.52)
        attachScreenshot("Landscape round control")

        let nextRound = app.buttons["Tap to complete round 2"]
        XCUIDevice.shared.orientation = .portrait
        expectation(for: NSPredicate { _, _ in app.frame.height > app.frame.width && nextRound.frame.midY > clock.frame.midY }, evaluatedWith: nil)
        waitForExpectations(timeout: 5)
        XCTAssertGreaterThan(clock.frame.width, app.frame.width * 0.78)
        XCTAssertTrue(nextRound.isHittable)
        attachScreenshot("Portrait round control")
        XCTAssertFalse(app.progressIndicators["timerProgress"].exists)
        let detailedFrame = clock.frame
        nextRound.tap()
        XCTAssertTrue(undo.waitForExistence(timeout: 3))
        XCTAssertTrue(delta.exists)
        XCTAssertFalse(app.staticTexts["THIS ROUND"].exists)
        XCTAssertEqual(clock.frame.midY, detailedFrame.midY, accuracy: 1)
        XCTAssertEqual(clock.frame.height, detailedFrame.height, accuracy: 1)
        undo.tap()
        XCTAssertTrue(app.staticTexts["THIS ROUND"].waitForExistence(timeout: 2))
        XCTAssertTrue(nextRound.isHittable)
        XCTAssertEqual(clock.frame.midY, detailedFrame.midY, accuracy: 1)
        endWorkout(in: app)
        finishAndReturnHome(in: app)
    }

    func testRoundLayoutAndSkipRestWithSplitsOpen() {
        let app = XCUIApplication()
        // Start from the default one-set configuration regardless of earlier workouts.
        app.launchArguments += ["-LastUsedConfig.FT", "default"]
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        app.launchArguments += ["-com.rxtimer.settings.defaultPerformance", "NO"]
        app.launch()

        let mode = app.staticTexts["FOR TIME"].firstMatch
        XCTAssertTrue(mode.waitForExistence(timeout: 5))
        mode.tap()
        app.buttons["Increase Sets"].tap()
        app.buttons["Start Workout"].tap()
        skipCountdown(in: app)

        XCTAssertTrue(app.buttons["Finish Set"].isHittable)
        let round = app.buttons["Tap to complete round 1"]
        let clock = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Elapsed Time: ")).firstMatch
        XCTAssertTrue(round.isHittable)
        XCTAssertTrue(clock.exists)
        XCTAssertGreaterThan(round.frame.minY, clock.frame.maxY)
        XCTAssertTrue(app.buttons["Show details"].isHittable)
        attachScreenshot("Clock landscape")
        app.buttons["Show details"].tap()
        XCTAssertGreaterThan(clock.frame.width, app.frame.width * 0.52)
        attachScreenshot("Landscape round control")

        XCUIDevice.shared.orientation = .portrait
        expectation(for: NSPredicate { _, _ in app.frame.height > app.frame.width && round.frame.midY > clock.frame.midY }, evaluatedWith: nil)
        waitForExpectations(timeout: 5)
        XCTAssertGreaterThan(clock.frame.width, app.frame.width * 0.78)
        XCTAssertTrue(round.isHittable)
        attachScreenshot("Portrait round control")
        XCTAssertFalse(app.progressIndicators["timerProgress"].exists)
        round.tap()
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 3))
        app.buttons["Pause workout"].tap()
        let play = app.buttons["Resume from clock"]
        XCTAssertTrue(play.waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Undo"].exists)
        XCTAssertFalse(app.buttons["Undo Last Round"].exists)
        XCTAssertTrue(app.buttons["endWorkoutEarly"].isHittable)
        play.tap()
        XCTAssertTrue(app.buttons["Tap to complete round 2"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Undo"].exists)
        app.buttons["Tap to complete round 2"].tap()
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 3))
        attachScreenshot("Round comparison")
        XCTAssertEqual(app.buttons["Tap to complete round 3"].value as? String, "2 rounds logged")
        app.buttons["Undo"].tap()
        XCTAssertEqual(app.buttons["Tap to complete round 2"].value as? String, "1 round logged")
        let last = app.descendants(matching: .any)["lastRoundSplit"]
        XCTAssertFalse(last.exists)
        app.buttons["Hide details"].tap()
        XCTAssertTrue(last.waitForExistence(timeout: 3))
        XCTAssertGreaterThan(last.frame.minY, clock.frame.maxY)
        XCTAssertLessThan(last.frame.maxY, app.buttons["Finish Set"].frame.minY)

        app.buttons["Splits"].tap()
        let split = app.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH %@", "Set 1, round 1. Split")
        ).firstMatch
        XCTAssertTrue(split.waitForExistence(timeout: 5))
        XCTAssertTrue(clock.isHittable)
        XCTAssertTrue(app.buttons["Tap to complete round 2"].isHittable)
        XCTAssertTrue(app.buttons["Finish Set"].isHittable)
        attachScreenshot("Portrait larger clock with splits")
        app.buttons["Finish Set"].tap()
        let skipRest = app.buttons["Skip Rest and Start Next Set"]
        XCTAssertTrue(skipRest.waitForExistence(timeout: 5))
        XCTAssertTrue(skipRest.isHittable)
        attachScreenshot("Rest with split table open")
        skipRest.tap()
        XCTAssertTrue(app.buttons["Pause workout"].waitForExistence(timeout: 5))
        XCTAssertFalse(skipRest.exists)
        XCTAssertFalse(last.exists)
        XCTAssertEqual(round.value as? String, "0 rounds logged")

        XCUIDevice.shared.orientation = .landscapeLeft
        endWorkout(in: app)
        let firstSet = app.buttons["Set 1, 2 rounds"]
        let secondSet = app.buttons["Set 2, 1 round"]
        XCTAssertTrue(firstSet.isSelected)
        secondSet.tap()
        XCTAssertFalse(app.staticTexts["No rounds logged"].exists)
        XCTAssertTrue(secondSet.isSelected)
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(secondSet.isSelected)
        firstSet.tap()
        XCTAssertFalse(app.staticTexts["No rounds logged"].exists)
        XCTAssertTrue(app.buttons["Repeat this workout"].isHittable)
        finishAndReturnHome(in: app)
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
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
        XCTAssertFalse(app.buttons["endWorkoutEarly"].exists)
        let finish = app.buttons["Finish Workout"]
        XCTAssertTrue(finish.waitForExistence(timeout: 5))
        finish.tap()
        XCTAssertTrue(app.buttons["Oops, I’m not done"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["WORKOUT FINISHED"].exists)
        XCTAssertFalse(app.buttons["Show details"].exists)
        XCTAssertFalse(app.buttons["Hide details"].exists)
        XCTAssertFalse(app.buttons["Resume from clock"].exists)
        XCTAssertFalse(app.buttons["Tap to resume"].exists)
        XCTAssertTrue(app.buttons["Repeat this workout"].waitForExistence(timeout: 9))
    }
}

extension WorkoutRepeatUITests {
    func testAutomaticEMOMSetAndUndo() {
        let app = XCUIApplication()
        app.launchArguments += ["-LastUsedConfig.EMOM", "default", "-com.rxtimer.settings.audioEnabled", "YES"]
        app.launch()
        let mode = app.staticTexts["EMOM"].firstMatch
        XCTAssertTrue(mode.waitForExistence(timeout: 5))
        mode.tap()
        app.buttons["Increase Sets"].tap()
        app.buttons["Start Workout"].tap()
        skipCountdown(in: app)
        XCTAssertFalse(app.buttons["Mark Done"].exists)
        XCTAssertFalse(app.buttons["Tap to complete round 1"].exists)
        let finish = app.buttons["Finish Set"]
        XCTAssertGreaterThan(finish.frame.width, app.frame.width * 0.8)
        attachScreenshot("Automatic EMOM")
        finish.tap()
        let undo = app.buttons["Undo Finish Set"]
        XCTAssertTrue(undo.waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Oops, I’m not done"].exists)
        let skip = app.buttons["Skip Rest and Start Next Set"]
        XCTAssertTrue(skip.isHittable)
        XCTAssertEqual(undo.frame.width, skip.frame.width, accuracy: 2)
        XCTAssertEqual(undo.frame.height, skip.frame.height, accuracy: 2)
        attachScreenshot("EMOM rest and Undo")
        undo.tap()
        XCTAssertTrue(finish.waitForExistence(timeout: 3))
        finish.tap()
        XCTAssertTrue(undo.waitForExistence(timeout: 3))
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: undo)
        waitForExpectations(timeout: 8)
        XCTAssertGreaterThan(skip.frame.width, app.frame.width * 0.8)
        attachScreenshot("EMOM rest after Undo expires")
        skip.tap()
        endWorkout(in: app)
        finishAndReturnHome(in: app)
    }
}

extension WorkoutRepeatUITests {
    func testActiveLayoutMatrix() {
        let app = XCUIApplication()
        app.launchArguments += ["-LastUsedConfig.FT", "default", "-LastUsedConfig.EMOM", "default",
                                "-LastUsedConfig.AMRAP", "default"]
        XCUIDevice.shared.orientation = .portrait
        defer { XCUIDevice.shared.orientation = .portrait }
        app.launchArguments += ["-com.rxtimer.settings.defaultPerformance", "NO"]
        app.launch()
        for (mode, capped) in [("AMRAP", false), ("FOR TIME", false), ("FOR TIME", true), ("EMOM", false)] {
            let entry = app.staticTexts[mode].firstMatch
            XCTAssertTrue(entry.waitForExistence(timeout: 8))
            entry.tap()
            if capped {
                let cap = app.buttons["Time cap"]
                XCTAssertTrue(cap.waitForExistence(timeout: 4))
                cap.tap()
                XCTAssertTrue(app.buttons["Cap per set"].exists)
            }
            app.buttons["Start Workout"].tap()
            skipCountdown(in: app)
            XCTAssertTrue(app.buttons["Show details"].exists)
            let label = mode + (capped ? " capped" : "")
            for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
                XCUIDevice.shared.orientation = orientation
                let landscape = orientation == .landscapeLeft
                expectation(for: NSPredicate { _, _ in (app.frame.width > app.frame.height) == landscape }, evaluatedWith: nil)
                waitForExpectations(timeout: 6)
                for _ in 0..<2 {
                    let performance = app.buttons["Hide details"].exists
                    let toggle = app.buttons[performance ? "Hide details" : "Show details"]
                    let finish = app.buttons["Finish Workout"]
                    XCTAssertTrue(toggle.isHittable)
                    XCTAssertTrue(finish.isHittable)
                    XCTAssertGreaterThanOrEqual(finish.frame.height, app.frame.height * 0.09)
                    XCTAssertGreaterThanOrEqual(toggle.frame.height, 44)
                    if landscape && performance {
                        let first = app.staticTexts[mode == "EMOM" ? "SET ELAPSED" : "THIS ROUND"]
                        let second = app.staticTexts[mode == "EMOM" ? "SET LEFT" : "LAST ROUND"]
                        XCTAssertGreaterThan(second.frame.minY, first.frame.maxY)
                        XCTAssertLessThan(second.frame.maxY, finish.frame.minY)
                    }
                    if mode != "EMOM" {
                        XCTAssertFalse(app.staticTexts["ROUNDS LOGGED"].exists)
                        let log = app.buttons["Tap to complete round 1"]
                        XCTAssertEqual(log.value as? String, "0 rounds logged")
                        XCTAssertFalse(app.descendants(matching: .any)["lastRoundSplit"].exists)
                        XCTAssertTrue(log.isHittable)
                        XCTAssertEqual(log.frame.width, finish.frame.width, accuracy: 2)
                    }
                    if mode == "FOR TIME" {
                        let noCap = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "NO CAP")).firstMatch
                        XCTAssertFalse(noCap.exists)
                        let cap = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "20:00 CAP")).firstMatch
                        XCTAssertEqual(cap.exists, capped)
                    }
                    attachScreenshot(label + (landscape ? " landscape " : " portrait ") + (performance ? "Performance" : "Clock"))
                    toggle.tap()
                    XCTAssertTrue(app.buttons[performance ? "Show details" : "Hide details"].waitForExistence(timeout: 3))
                }
            }
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.40)).tap()
            XCTAssertTrue(app.buttons["Resume from clock"].waitForExistence(timeout: 4))
            attachScreenshot(label + " paused")
            app.buttons["Tap to resume"].tap()
            endWorkout(in: app)
            finishAndReturnHome(in: app)
            XCUIDevice.shared.orientation = .portrait
        }
    }
}

extension WorkoutRepeatUITests {
    func testPausedClockResumesInBothLayouts() {
        let app = XCUIApplication()
        app.launchArguments += ["-LastUsedConfig.FT", "default"]
        XCUIDevice.shared.orientation = .portrait
        defer { XCUIDevice.shared.orientation = .portrait }
        app.launch()
        startForTime(in: app)
        for wide in [false, true] {
            if wide { XCUIDevice.shared.orientation = .landscapeLeft }
            for _ in 0..<2 {
                let performance = app.buttons["Hide details"].exists
                let pause = app.buttons["Pause workout"]
                XCTAssertTrue(pause.isHittable)
                XCTAssertGreaterThan(pause.frame.width, app.frame.width * 0.75)
                attachScreenshot((wide ? "Landscape" : "Portrait") + (performance ? " Performance running" : " Clock running"))
                pause.tap()
                let play = app.buttons["Resume from clock"]
                XCTAssertTrue(play.waitForExistence(timeout: 3))
                XCTAssertFalse(app.buttons["Resume workout"].exists)
                XCTAssertFalse(app.buttons["Resume"].exists)
                XCTAssertFalse(app.buttons["Restart"].exists)
                let end = app.buttons["endWorkoutEarly"]
                XCTAssertTrue(end.isHittable)
                XCTAssertGreaterThanOrEqual(end.frame.height, 72)
                XCTAssertTrue(app.buttons["Tap to resume"].isHittable)
                attachScreenshot((wide ? "Landscape" : "Portrait") + (performance ? " Performance" : " Clock"))
                play.tap()
                XCTAssertTrue(app.buttons["Pause workout"].waitForExistence(timeout: 3))
                app.buttons[performance ? "Hide details" : "Show details"].tap()
            }
        }
        app.buttons["Pause workout"].tap()
        app.buttons["endWorkoutEarly"].tap()
        app.buttons["Oops, I’m not done"].tap()
        let resume = app.buttons["Resume from clock"]
        XCTAssertTrue(resume.waitForExistence(timeout: 3))
        resume.tap()
        endWorkout(in: app)
    }
}

extension WorkoutRepeatUITests {
    func testGetReadyInBothOrientations() {
        let app = XCUIApplication()
        app.launchArguments += ["-LastUsedConfig.FT", "default"]
        XCUIDevice.shared.orientation = .portrait
        defer { XCUIDevice.shared.orientation = .portrait }
        app.launch()
        for wide in [false, true] {
            if wide { XCUIDevice.shared.orientation = .landscapeLeft }
            app.staticTexts["FOR TIME"].firstMatch.tap()
            app.buttons["Start Workout"].tap()
            let skip = app.buttons["Skip countdown and start workout"]
            XCTAssertTrue(skip.waitForExistence(timeout: 4))
            let title = app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", "Get Ready")).firstMatch
            let digits = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Starting in")).firstMatch
            attachScreenshot(wide ? "Get Ready landscape" : "Get Ready portrait")
            XCTAssertTrue(skip.isHittable)
            XCTAssertGreaterThan(title.frame.height, app.frame.height * 0.06)
            XCTAssertGreaterThan(digits.frame.height, app.frame.height * 0.35)
            XCTAssertLessThanOrEqual(title.frame.maxY, digits.frame.minY)
            XCTAssertLessThanOrEqual(digits.frame.maxY, skip.frame.minY)
            digits.tap()
            XCTAssertFalse(skip.exists)
            digits.tap()
            skipCountdown(in: app)
            endWorkout(in: app)
            finishAndReturnHome(in: app)
        }
    }
}

extension WorkoutRepeatUITests {
    func testDefaultClockSetting() {
        let app = XCUIApplication()
        app.launchArguments += ["-LastUsedConfig.FT", "default"]
        app.launch()
        app.buttons["Settings"].tap()
        let clock = app.buttons["Clock"]
        let performance = app.buttons["Performance"]
        XCTAssertTrue(performance.waitForExistence(timeout: 5))
        let original = performance.isSelected
        performance.tap()
        XCTAssertTrue(performance.isSelected)
        attachScreenshot("Clock settings")
        app.buttons["Close settings"].tap()
        app.terminate()
        app.launch()
        startForTime(in: app)
        let switchToClock = app.buttons["Hide details"]
        XCTAssertTrue(switchToClock.waitForExistence(timeout: 4))
        switchToClock.tap()
        endWorkout(in: app)
        finishAndReturnHome(in: app)

        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        app.buttons["Settings"].tap()
        XCTAssertTrue(performance.waitForExistence(timeout: 5))
        XCTAssertTrue(performance.isSelected)
        clock.tap()
        XCTAssertTrue(clock.isSelected)
        attachScreenshot("Clock settings landscape")
        app.buttons["Close settings"].tap()
        startForTime(in: app)
        XCTAssertTrue(app.buttons["Show details"].waitForExistence(timeout: 4))
        endWorkout(in: app)
        finishAndReturnHome(in: app)
        if original {
            app.buttons["Settings"].tap()
            performance.tap()
            app.buttons["Close settings"].tap()
        }
    }
}

extension WorkoutRepeatUITests {
    func testRepeatFromHistoryOpensConfiguration() {
        let app = XCUIApplication()
        app.launchArguments += ["-LastUsedConfig.FT", "default"]
        XCUIDevice.shared.orientation = .portrait
        defer { XCUIDevice.shared.orientation = .portrait }
        app.launch()
        startForTime(in: app)
        endWorkout(in: app)
        finishAndReturnHome(in: app)
        app.buttons["Workout History"].tap()
        let filter = app.buttons["For Time"]
        XCTAssertTrue(filter.waitForExistence(timeout: 5))
        filter.tap()
        let row = app.buttons["historyRow-FT"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.buttons["Return to history"].waitForExistence(timeout: 5))
        // Only iPad rotates into the split history layout. iPhone keeps the full summary.
        let phone = UIDevice.current.userInterfaceIdiom == .phone
        if !phone { XCUIDevice.shared.orientation = .landscapeLeft }
        let repeatButton = app.buttons[phone ? "Repeat this workout" : "Repeat workout"]
        XCTAssertTrue(repeatButton.waitForExistence(timeout: 5))
        repeatButton.tap()
        XCTAssertTrue(app.buttons["Start Workout"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Pause workout"].exists)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Workout History"].waitForExistence(timeout: 5))
    }
}

extension WorkoutRepeatUITests {
    func testPhoneSettingsClockChoices() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone)
        let app = XCUIApplication()
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        app.buttons["Settings"].tap()
        let clock = app.buttons["Clock"]
        let performance = app.buttons["Performance"]
        XCTAssertTrue(clock.waitForExistence(timeout: 5))
        let original = performance.isSelected ? performance : clock
        for choice in [clock, performance] {
            choice.tap()
            XCTAssertTrue(choice.isSelected)
            XCTAssertNotEqual(clock.isSelected, performance.isSelected)
            XCTAssertLessThan(clock.frame.maxX, performance.frame.minX)
            for label in ["Sound effects", "Countdown beeps", "Haptic feedback"] {
                XCTAssertTrue(app.switches[label].firstMatch.isHittable)
            }
            attachScreenshot("Settings" + choice.label)
        }
        original.tap()
        app.buttons["Close settings"].tap()
    }

    func testSettingsFeedbackAndRotation() {
        let app = XCUIApplication()
        XCUIDevice.shared.orientation = .portrait
        defer { XCUIDevice.shared.orientation = .portrait }
        app.launch()
        app.buttons["Settings"].tap()
        let sound = app.switches["Sound effects"].firstMatch
        let beeps = app.switches["Countdown beeps"].firstMatch
        let haptics = app.switches["Haptic feedback"].firstMatch
        XCTAssertTrue(sound.waitForExistence(timeout: 5))
        func isOn(_ control: XCUIElement) -> Bool { control.value as? String == "1" }
        func set(_ control: XCUIElement, _ enabled: Bool) {
            if isOn(control) != enabled {
                control.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
            }
            XCTAssertEqual(isOn(control), enabled)
        }
        let original = (sound: isOn(sound), beeps: isOn(beeps), haptics: isOn(haptics))
        let performance = app.buttons["Performance"].isSelected
        app.buttons["Clock"].tap()
        set(sound, true)
        set(beeps, true)
        set(haptics, true)
        XCTAssertTrue(haptics.isHittable)
        attachScreenshot("SettingsPortrait")
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(haptics.isHittable)
        XCTAssertTrue(app.buttons["Clock"].isSelected)
        attachScreenshot("SettingsLandscape")
        set(sound, false)
        XCTAssertFalse(beeps.isEnabled)
        set(haptics, false)
        app.buttons["Close settings"].tap()
        app.terminate()
        app.launch()
        app.buttons["Settings"].tap()
        XCTAssertTrue(sound.waitForExistence(timeout: 5))
        XCTAssertFalse(isOn(sound))
        XCTAssertFalse(isOn(haptics))
        XCTAssertFalse(beeps.isEnabled)
        set(sound, true)
        XCTAssertTrue(beeps.isEnabled)
        XCTAssertTrue(isOn(beeps))
        set(beeps, false)
        set(beeps, original.beeps)
        set(sound, original.sound)
        set(haptics, original.haptics)
        if performance { app.buttons["Performance"].tap() }
        app.buttons["Close settings"].tap()
    }
}

extension WorkoutRepeatUITests {
    func testConfigureTimerControls() {
        let app = XCUIApplication()
        app.launchArguments += ["-LastUsedConfig.FT", "default", "-LastUsedConfig.EMOM", "default",
                                "-LastUsedConfig.AMRAP", "default"]
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        let start = app.buttons["Start Workout"]
        let rest = app.buttons["Rest between sets"]
        func open(_ title: String) {
            let card = app.staticTexts[title].firstMatch
            XCTAssertTrue(card.waitForExistence(timeout: 6))
            card.tap()
            XCTAssertTrue(start.waitForExistence(timeout: 5))
        }

        open("AMRAP")
        XCTAssertFalse(rest.exists)
        app.buttons["20 min"].tap()
        XCTAssertEqual(app.buttons["Time per set"].value as? String, "20:00")
        app.buttons["Increase Sets"].tap()
        app.buttons["30 sec"].tap()
        XCTAssertEqual(rest.value as? String, "00:30")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '40:30'")).firstMatch.exists)
        app.buttons["None"].tap()
        XCTAssertEqual(rest.value as? String, "00:00")
        app.buttons["Decrease Sets"].tap()
        XCTAssertFalse(rest.exists)
        app.buttons["Cancel"].tap()

        open("FOR TIME")
        XCTAssertFalse(app.buttons["Cap per set"].exists)
        app.buttons["Time cap"].tap()
        let cap = app.buttons["Cap per set"]
        cap.tap()
        let minutes = app.pickerWheels.element(boundBy: 0)
        XCTAssertTrue(minutes.waitForExistence(timeout: 4))
        minutes.adjust(toPickerWheelValue: "15 min")
        XCTAssertTrue(start.isHittable)
        app.buttons["No cap"].tap()
        app.buttons["Time cap"].tap()
        XCTAssertEqual(cap.value as? String, "15:00")
        app.buttons["Cancel"].tap()

        open("EMOM")
        app.buttons["Increase Intervals per set"].tap()
        let interval = app.buttons["Interval length"]
        interval.tap()
        XCTAssertTrue(minutes.waitForExistence(timeout: 4))
        minutes.adjust(toPickerWheelValue: "0 min")
        XCTAssertFalse(start.isEnabled)
        app.pickerWheels.element(boundBy: 1).adjust(toPickerWheelValue: "30 sec")
        XCTAssertTrue(start.isEnabled)
        XCTAssertEqual(interval.value as? String, "00:30")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '05:30'")).firstMatch.exists)
        app.buttons["Cancel"].tap()
    }
}

extension WorkoutRepeatUITests {
    func testHomeWithAndWithoutQuickStart() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments += ["-LastStartedWorkoutConfiguration", "default",
                                "-LastUsedConfig.FT", "default", "-LastUsedConfig.EMOM", "default",
                                "-LastUsedConfig.AMRAP", "default", "-com.rxtimer.settings.defaultPerformance", "NO"]
        app.launch()
        let quick = app.buttons["startLastWorkout"]
        let emom = app.staticTexts["EMOM"].firstMatch
        XCTAssertTrue(emom.waitForExistence(timeout: 5))
        XCTAssertFalse(quick.exists)
        XCTAssertTrue(app.buttons["Settings"].isHittable)
        XCTAssertTrue(app.buttons["Workout History"].isHittable)
        attachScreenshot("NoQuick")
        emom.tap()
        app.buttons["Interval length"].tap()
        app.pickerWheels.element(boundBy: 0).adjust(toPickerWheelValue: "0 min")
        app.pickerWheels.element(boundBy: 1).adjust(toPickerWheelValue: "3 sec")
        app.buttons["Start Workout"].tap()
        skipCountdown(in: app)
        app.buttons["Show details"].tap()
        XCTAssertTrue(app.buttons["Hide details"].waitForExistence(timeout: 3))
        app.buttons["Hide details"].tap()
        endWorkout(in: app)
        finishAndReturnHome(in: app)
        XCTAssertTrue(quick.waitForExistence(timeout: 5))
        XCTAssertTrue(quick.isHittable)
        for title in ["FOR TIME", "AMRAP", "EMOM"] {
            XCTAssertTrue(app.staticTexts[title].firstMatch.isHittable)
        }
        attachScreenshot("WithQuick")
        quick.tap()
        skipCountdown(in: app)
        XCTAssertTrue(app.buttons["Show details"].isHittable)
        endWorkout(in: app)
        finishAndReturnHome(in: app)
    }
}

extension WorkoutRepeatUITests {
    func testLiveSplitsShowLatestRoundAndSwitchSets() {
        let app = XCUIApplication()
        app.launchArguments += ["-LastUsedConfig.FT", "default", "-com.rxtimer.settings.defaultPerformance", "NO"]
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launch()
        app.staticTexts["FOR TIME"].firstMatch.tap()
        app.buttons["Increase Sets"].tap()
        app.buttons["Start Workout"].tap()
        skipCountdown(in: app)
        app.buttons["Splits"].tap()
        XCTAssertTrue(app.staticTexts["No rounds logged"].waitForExistence(timeout: 3))
        func split(_ set: Int, _ number: Int) -> XCUIElement {
            app.descendants(matching: .any).matching(
                NSPredicate(format: "label BEGINSWITH %@", "Set \(set), round \(number). Split")
            ).firstMatch
        }
        for number in 1...7 {
            app.buttons["Tap to complete round \(number)"].tap()
        }
        let latest = split(1, 7)
        XCTAssertTrue(latest.waitForExistence(timeout: 3))
        XCTAssertLessThanOrEqual(latest.frame.maxX, app.frame.maxX)
        let undo = app.buttons["Undo"]
        XCTAssertTrue(undo.isHittable)
        if app.frame.width > app.frame.height {
            XCTAssertGreaterThan(app.buttons["Finish Set"].frame.minY - undo.frame.maxY, 48)
        }
        attachScreenshot("Latest split and round confirmation")
        undo.tap()
        XCTAssertFalse(latest.exists)
        XCTAssertTrue(split(1, 6).exists)
        app.buttons["Finish Set"].tap()
        app.buttons["Skip Rest and Start Next Set"].tap()
        XCTAssertTrue(app.staticTexts["No rounds logged"].waitForExistence(timeout: 3))
        app.buttons["Set 1"].tap()
        XCTAssertTrue(split(1, 6).waitForExistence(timeout: 3))
        app.buttons["Tap to complete round 1"].tap()
        XCTAssertTrue(split(2, 1).waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Set 2"].isSelected)
        XCTAssertFalse(split(1, 6).exists)
        endWorkout(in: app)
        finishAndReturnHome(in: app)
    }
}

extension WorkoutRepeatUITests {
    func testSummarySetSelectionAndDone() {
        let app = XCUIApplication()
        app.launchArguments += ["-LastUsedConfig.FT", "default", "-LastUsedConfig.AMRAP", "default"]
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        for mode in ["AMRAP", "FOR TIME"] {
            app.staticTexts[mode].firstMatch.tap()
            app.buttons["Increase Sets"].tap()
            app.buttons["Start Workout"].tap()
            skipCountdown(in: app)
            app.buttons["Tap to complete round 1"].tap()
            app.buttons["Finish Set"].tap()
            app.buttons["Skip Rest and Start Next Set"].tap()
            endWorkout(in: app)
            let first = app.buttons["Set 1, 2 rounds"]
            let second = app.buttons["Set 2, 1 round"]
            XCTAssertTrue(first.isSelected)
            XCTAssertTrue(second.isHittable)
            second.tap()
            XCTAssertTrue(second.isSelected)
            XCTAssertTrue(app.staticTexts["Set 2 of 2"].exists)
            first.tap()
            XCTAssertTrue(first.isSelected)
            XCTAssertTrue(app.buttons["Repeat this workout"].isHittable)
            attachScreenshot(mode + " summary")
            finishAndReturnHome(in: app)
        }
    }
}

extension WorkoutRepeatUITests {
    func testTapRestToPauseAndResume() {
        let app = XCUIApplication()
        app.launchArguments += ["-LastUsedConfig.FT", "default", "-LastUsedConfig.AMRAP", "default",
                                "-LastUsedConfig.EMOM", "default"]
        XCUIDevice.shared.orientation = .portrait
        defer { XCUIDevice.shared.orientation = .portrait }
        app.launch()
        for mode in ["AMRAP", "FOR TIME", "EMOM"] {
            app.staticTexts[mode].firstMatch.tap()
            app.buttons["Increase Sets"].tap()
            app.buttons["Start Workout"].tap()
            skipCountdown(in: app)
            app.buttons["Finish Set"].tap()
            let pause = app.buttons["Pause rest"]
            XCTAssertTrue(pause.waitForExistence(timeout: 5))
            pause.tap()
            let resume = app.buttons["Resume rest"]
            XCTAssertTrue(resume.waitForExistence(timeout: 5))
            let frozen = resume.value as? String
            XCTAssertNotNil(frozen)
            if mode == "FOR TIME" && UIDevice.current.userInterfaceIdiom == .pad {
                XCUIDevice.shared.orientation = .landscapeLeft
            }
            sleep(1)
            XCTAssertEqual(resume.value as? String, frozen)
            XCTAssertTrue(app.buttons["endWorkoutEarly"].isHittable)
            attachScreenshot(mode + " paused rest")
            resume.tap()
            XCTAssertTrue(pause.waitForExistence(timeout: 5))
            app.buttons["Skip Rest and Start Next Set"].tap()
            endWorkout(in: app)
            finishAndReturnHome(in: app)
        }
    }
}

extension WorkoutRepeatUITests {
    func testEndEarlyDuringWorkAndRest() {
        let app = XCUIApplication()
        app.launchArguments += ["-LastUsedConfig.FT", "default"]
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        app.staticTexts["FOR TIME"].firstMatch.tap()
        app.buttons["Increase Sets"].tap()
        app.buttons["Start Workout"].tap()
        skipCountdown(in: app)

        let end = app.buttons["End Early"]
        let undo = app.buttons["Oops, I’m not done"]
        XCTAssertTrue(end.isHittable)
        end.tap()
        XCTAssertTrue(undo.waitForExistence(timeout: 3))
        undo.tap()
        app.buttons["Finish Set"].tap()
        let skip = app.buttons["Skip Rest and Start Next Set"]
        XCTAssertTrue(skip.waitForExistence(timeout: 3))
        end.tap()
        XCTAssertTrue(undo.waitForExistence(timeout: 3))
        undo.tap()
        XCTAssertTrue(skip.waitForExistence(timeout: 3))
        skip.tap()
        XCTAssertTrue(app.buttons["Finish Workout"].waitForExistence(timeout: 3))
        XCTAssertFalse(end.exists)
        endWorkout(in: app)
        finishAndReturnHome(in: app)
    }
}

extension WorkoutRepeatUITests {
    func testHomeToolbarDestinations() {
        let app = XCUIApplication()
        XCUIDevice.shared.orientation = .portrait
        // Mask leftover simulator recovery data for this Home-only launch.
        app.launchArguments += ["-com.workoutTimer.activeWorkoutState", "none"]
        app.launch()
        let settings = app.buttons["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 8))
        XCTAssertTrue(app.navigationBars.firstMatch.staticTexts["RxTimer"].firstMatch.exists)
        settings.tap()
        app.buttons["Close settings"].tap()
        app.buttons["Workout History"].tap()
        app.buttons["Close history"].tap()
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["FOR TIME"].firstMatch.isHittable)
    }
}
