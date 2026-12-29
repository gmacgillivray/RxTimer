import XCTest
import Combine
import UIKit
@testable import WorkoutTimer

final class TimerViewModelTests: XCTestCase {
    func testConfirmWorkoutRejectsDoubleTapAndSavesOriginalFinishOnce() throws {
        for paused in [false, true] {
            let workout = FinishHarness(configuration: .init(timerType: .forTime))
            workout.startAfterCountdown()
            workout.advance(by: 12)
            let timer = workout.timer
            if paused { timer.pauseTapped() }
            timer.requestManualFinish(endEntireWorkout: paused)
            timer.confirmWorkout()
            workout.advance(by: 0.649)
            XCTAssertFalse(timer.canConfirmWorkout)
            timer.confirmWorkout()
            XCTAssertNil(timer.result)
            workout.advance(by: 0.002)
            XCTAssertTrue(timer.canConfirmWorkout)
            timer.confirmWorkout()
            XCTAssertEqual(timer.state, .finished)
            timer.confirmWorkout()
            timer.undoManualFinish()
            workout.advance(by: 5)
            try workout.checkResult(completed: !paused, duration: 12, firstSplit: 12)
        }
    }

    func testFinishGuardAllowsImmediateUndoAndDoesNotConfirmASet() {
        let workout = FinishHarness(configuration: .init(timerType: .forTime, numSets: 2, restDurationSeconds: 30))
        workout.startAfterCountdown()
        workout.advance(by: 10)
        let timer = workout.timer
        timer.requestManualFinish()
        workout.advance(by: 1)
        XCTAssertFalse(timer.canConfirmWorkout)
        timer.confirmWorkout()
        XCTAssertEqual(timer.state, .resting)
        timer.undoManualFinish()
        timer.pauseTapped()
        timer.requestManualFinish(endEntireWorkout: true)
        timer.undoManualFinish()
        XCTAssertEqual(timer.state, .paused)
        XCTAssertNil(timer.manualTransition)
        XCTAssertNil(timer.result)
    }

    func testManualFinishClosesOnlyActiveRoundAtTapTime() throws {
        for config in [TimerConfiguration(timerType: .forTime),
                       TimerConfiguration(timerType: .amrap, durationSeconds: 60),
                       TimerConfiguration(timerType: .emom, numIntervals: 3, intervalDurationSeconds: 20)] {
            let workout = FinishHarness(configuration: config)
            workout.startAfterCountdown()
            workout.advance(by: 8)
            workout.timer.requestManualFinish()
            workout.advance(by: 2)
            workout.timer.undoManualFinish()
            XCTAssertEqual(workout.timer.roundCount, 0)
            workout.timer.pauseTapped()
            workout.advance(by: 4)
            workout.timer.requestManualFinish(endEntireWorkout: true)
            workout.advance(by: 5)
            let result = try XCTUnwrap(workout.timer.result)
            XCTAssertEqual(result.roundSplits.flatMap { $0.map(\.splitTime) }, config.timerType == .emom ? [] : [10])
        }
    }



    var viewModel: TimerViewModel!
    var configuration: TimerConfiguration!

    override func setUp() {
        super.setUp()
        // Setup a standard "For Time" configuration
        configuration = TimerConfiguration(
            timerType: .forTime,
            numSets: 1
        )
        viewModel = TimerViewModel(configuration: configuration)
    }

    override func tearDown() {
        viewModel = nil
        configuration = nil
        super.tearDown()
    }

    func testFailedHistorySaveRetriesAfterRelaunchWithoutDuplicatingWorkout() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let pending = root.appendingPathComponent("pending")
        let store = root.appendingPathComponent("history.sqlite")
        let suite = "RxTimer.PendingSave.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let stateManager = WorkoutStateManager(userDefaults: defaults)
        let config = TimerConfiguration(timerType: .forTime)
        let secondWorkout = WorkoutState(configuration: config, elapsedSeconds: 42)
        let summary: WorkoutSummaryData
        do {
            let failingStore = PersistenceController(storeURL: store, pendingDirectory: pending) {
                throw CocoaError(.fileWriteUnknown)
            }
            var now = Date()
            let engine = TimerEngine(configuration: config, restoredState: nil, now: { now })
            let timer = TimerViewModel(
                configuration: config,
                stateManager: stateManager,
                persistence: failingStore,
                engine: engine
            )
            timer.startTapped()
            timer.skipCountdown()
            now.addTimeInterval(45)
            timer.completeRound()
            now.addTimeInterval(50)
            timer.completeRound()
            timer.completeSetTapped()
            summary = try XCTUnwrap(timer.result)
            XCTAssertTrue(summary.wasCompleted)
            XCTAssertEqual(summary.roundSplitSets.first?.map(\.splitTime), [45, 50])
            XCTAssertEqual(summary.roundSplitSets.first?.compactMap(\.setElapsed), [45, 95])
            XCTAssertTrue(failingStore.fetchAllWorkouts().isEmpty)
            XCTAssertTrue(failingStore.hasFinalizedWorkout(summary.id))
            XCTAssertNil(stateManager.loadState())
            XCTAssertTrue(failingStore.saveWorkout(secondWorkout, wasCompleted: false))
            let staleSnapshot = WorkoutState(id: summary.id, configuration: config)
            XCTAssertTrue(failingStore.saveWorkout(staleSnapshot, wasCompleted: false))
        }

        let file = pending.appendingPathComponent(summary.id.uuidString).appendingPathExtension("json")
        let pendingData = try Data(contentsOf: file)
        let reopened = PersistenceController(storeURL: store, pendingDirectory: pending)
        reopened.retryPendingWorkouts()
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        try pendingData.write(to: file, options: .atomic) // Interrupted after saving history, before cleanup.
        reopened.retryPendingWorkouts()
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))

        let history = reopened.fetchAllWorkouts()
        XCTAssertEqual(history.count, 2)
        XCTAssertEqual(history.filter { $0.id == summary.id }.count, 1)
        XCTAssertEqual(history.first { $0.id == secondWorkout.id }?.totalDurationSeconds, 42)
        let saved = try XCTUnwrap(history.first { $0.id == summary.id })
        XCTAssertEqual(saved.id, summary.id)
        XCTAssertEqual(saved.totalDurationSeconds, summary.duration)
        XCTAssertEqual(saved.wasCompleted, summary.wasCompleted)
        XCTAssertEqual(saved.roundSplitSets.first?.map(\.splitTime), [45, 50])
        XCTAssertEqual(saved.roundSplitSets.first?.compactMap(\.setElapsed), [45, 95])
    }

    func testEMOMPublishesAndSavesIntervalAfterDelayedTick() throws {
        let config = TimerConfiguration(timerType: .emom, numIntervals: 5, intervalDurationSeconds: 20)
        var now = Date()
        let engine = TimerEngine(configuration: config, restoredState: nil, now: { now })
        let suite = "RxTimer.EMOM.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let stateManager = WorkoutStateManager(userDefaults: defaults)
        let timer = TimerViewModel(
            configuration: config,
            stateManager: stateManager,
            persistence: PersistenceController(inMemory: true),
            engine: engine
        )
        defer { timer.resetTapped() }

        timer.startTapped()
        timer.skipCountdown()
        now.addTimeInterval(45)
        engine.tick()

        XCTAssertEqual(engine.currentInterval, 3)
        XCTAssertEqual(timer.currentInterval, 3)
        XCTAssertEqual(timer.timeText, "00:15")
        timer.pauseTapped()
        XCTAssertEqual(stateManager.loadState()?.currentInterval, 3)
    }

    func testEMOMRestoreDerivesIntervalAndClockFromElapsedTime() {
        let config = TimerConfiguration(timerType: .emom, numIntervals: 5, intervalDurationSeconds: 20)
        let snapshot = WorkoutState(
            configuration: config,
            state: .paused,
            elapsedSeconds: 45,
            currentInterval: 2
        )
        let engine = TimerEngine(configuration: config, restoredState: snapshot)
        let timer = TimerViewModel(configuration: config, restoredState: snapshot, engine: engine)

        XCTAssertEqual(engine.currentInterval, 3)
        XCTAssertEqual(timer.currentInterval, 3)
        XCTAssertEqual(timer.timeText, "00:15")
        XCTAssertEqual(timer.emomElapsedTimeText, "00:45")
    }

    func testInitialState() {
        XCTAssertEqual(viewModel.timeText, "00:00")
        XCTAssertEqual(viewModel.state, .idle)
        XCTAssertEqual(viewModel.currentSet, 1)
        XCTAssertEqual(viewModel.roundCount, 0)
    }

    func testFinishForTimePublishesAndSavesOneCompletedResult() throws {
        let workout = FinishHarness(configuration: TimerConfiguration(timerType: .forTime))
        workout.startAfterCountdown()
        workout.advance(by: 8)
        workout.timer.completeRound()
        workout.timer.pauseTapped()
        workout.advance(by: 100)
        workout.timer.resumeTapped()
        workout.advance(by: 4)
        workout.timer.completeSetTapped()
        workout.timer.finishTapped()

        try workout.checkResult(completed: true, duration: 12, firstSplit: 8)
    }

    func testFinishTimedAMRAPCountsBothSetsAndRestOnce() throws {
        let workout = FinishHarness(configuration: TimerConfiguration(
            timerType: .amrap, durationSeconds: 20, numSets: 2, restDurationSeconds: 10
        ))
        workout.startAfterCountdown()
        workout.advance(by: 5)
        workout.timer.completeRound()
        workout.advance(by: 15)
        XCTAssertEqual(workout.timer.state, .resting)
        workout.advance(by: 10)
        XCTAssertEqual(workout.timer.currentSet, 2)
        workout.advance(by: 8)
        workout.timer.pauseTapped()
        workout.advance(by: 100)
        workout.timer.resumeTapped()
        workout.advance(by: 12)
        workout.timer.finishTapped()

        try workout.checkResult(completed: true, duration: 50, firstSplit: 5)
    }

    func testForegroundRecoveryCarriesTimeAcrossWorkRestAndIntervals() throws {
        let workout = FinishHarness(configuration: TimerConfiguration(
            timerType: .emom, numIntervals: 3, intervalDurationSeconds: 20,
            numSets: 2, restDurationSeconds: 15
        ))
        workout.startAfterCountdown()
        workout.advance(by: 5)
        workout.timer.completeRound()
        workout.enterBackground()
        workout.advance(by: 99)
        XCTAssertEqual(workout.timer.currentSet, 1)

        workout.enterForeground()

        XCTAssertEqual(workout.timer.state, .running)
        XCTAssertEqual(workout.timer.currentSet, 2)
        XCTAssertEqual(workout.timer.currentInterval, 2)
        XCTAssertEqual(workout.timer.emomElapsedTimeText, "00:29")
        XCTAssertEqual(workout.timer.timeText, "00:11")
        let snapshot = try XCTUnwrap(workout.savedState)
        XCTAssertEqual(snapshot.elapsedSeconds, 29)
        XCTAssertEqual(snapshot.currentSet, 2)
        XCTAssertEqual(snapshot.currentInterval, 2)
        XCTAssertEqual(snapshot.progress?.setDurations.first?.restTime, 15)
    }

    func testForegroundRecoveryFinalizesExpiredWorkoutOnce() throws {
        let workout = FinishHarness(configuration: TimerConfiguration(
            timerType: .amrap, durationSeconds: 20, numSets: 2, restDurationSeconds: 10
        ))
        workout.startAfterCountdown()
        workout.advance(by: 5)
        workout.timer.completeRound()
        workout.enterBackground()
        workout.advance(by: 100)
        XCTAssertNil(workout.timer.result)

        workout.enterForeground()
        workout.enterBackground()
        workout.enterForeground()

        try workout.checkResult(completed: true, duration: 50, firstSplit: 5)
        XCTAssertNil(workout.savedState)
    }

    func testForegroundRecoveryLeavesPausedWorkoutPaused() throws {
        let workout = FinishHarness(configuration: TimerConfiguration(
            timerType: .amrap, durationSeconds: 20
        ))
        workout.startAfterCountdown()
        workout.advance(by: 5)
        workout.timer.pauseTapped()
        workout.enterBackground()
        workout.advance(by: 100)

        workout.enterForeground()

        XCTAssertEqual(workout.timer.state, .paused)
        XCTAssertNil(workout.timer.result)
        XCTAssertEqual(try XCTUnwrap(workout.savedState).elapsedSeconds, 5)
    }

    func testStopEarlyPublishesAndSavesOneIncompleteResult() throws {
        let workout = FinishHarness(configuration: TimerConfiguration(timerType: .forTime))
        workout.startAfterCountdown()
        workout.advance(by: 7)
        workout.timer.completeRound()
        workout.advance(by: 2)
        workout.timer.pauseTapped()
        workout.advance(by: 100)
        workout.timer.finishTapped()
        workout.timer.finishTapped()

        try workout.checkResult(completed: false, duration: 9, firstSplit: 7)
    }

    func testStartTransitionsToCountdown() {
        viewModel.startTapped()
        // Engine now starts with countdown first
        XCTAssertEqual(viewModel.state, .countdown)
    }

    func testQuickStartReloadsLastWorkoutAndStartsFreshCountdown() throws {
        let suite = "RxTimer.QuickStart.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let stateManager = WorkoutStateManager(userDefaults: defaults)
        let configuration = TimerConfiguration(
            timerType: .emom,
            numIntervals: 7,
            intervalDurationSeconds: 45,
            numSets: 2,
            restDurationSeconds: 35
        )

        do {
            let originalLaunch = LastWorkoutStore(userDefaults: defaults, stateManager: stateManager)
            let original = TimerViewModel(
                configuration: configuration,
                stateManager: stateManager,
                onWorkoutStarted: originalLaunch.recordStartedWorkout
            )
            defer { original.resetTapped() }
            original.startTapped()
            original.skipCountdown()
            original.completeRound()
            XCTAssertEqual(original.roundCount, 0, "EMOM advances automatically")
            original.completeSetTapped()
            original.skipRest()
            XCTAssertEqual(original.currentSet, 2)
        }

        let reloadedDefaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let reloadedLaunch = LastWorkoutStore(
            userDefaults: reloadedDefaults,
            stateManager: WorkoutStateManager(userDefaults: reloadedDefaults)
        )
        let quickStart = try XCTUnwrap(reloadedLaunch.startLastWorkout(), "A workout started before relaunch should be available")
        defer { quickStart.resetTapped() }

        XCTAssertEqual(quickStart.configuration, configuration)
        XCTAssertEqual(quickStart.state, .countdown)
        XCTAssertEqual(quickStart.getCurrentElapsed(), 0)
        XCTAssertEqual(quickStart.currentSet, 1)
        XCTAssertEqual(quickStart.roundCount, 0)
        XCTAssertEqual(quickStart.repCount, 0)
    }

    func testQuickStartUsesTheLatestModeAndIgnoresInvalidStorage() throws {
        let suite = "RxTimer.QuickStart.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let stateManager = WorkoutStateManager(userDefaults: defaults)
        let emom = TimerConfiguration(timerType: .emom, numIntervals: 7, intervalDurationSeconds: 45)
        let amrap = TimerConfiguration(timerType: .amrap, durationSeconds: 420)

        let freshLaunch = LastWorkoutStore(userDefaults: defaults, stateManager: stateManager)
        XCTAssertNil(freshLaunch.configuration)
        XCTAssertNil(freshLaunch.startLastWorkout())

        defaults.set(Data("invalid".utf8), forKey: LastWorkoutStore.storageKey)
        let launch = LastWorkoutStore(userDefaults: defaults, stateManager: stateManager)
        XCTAssertNil(launch.configuration)
        XCTAssertNil(launch.startLastWorkout())

        for configuration in [emom, amrap] {
            let timer = TimerViewModel(
                configuration: configuration,
                stateManager: stateManager,
                onWorkoutStarted: launch.recordStartedWorkout
            )
            timer.startTapped()
            XCTAssertEqual(timer.state, .countdown)
            timer.resetTapped()
        }

        let reloaded = LastWorkoutStore(userDefaults: defaults, stateManager: stateManager)
        let timer = try XCTUnwrap(reloaded.startLastWorkout())
        defer { timer.resetTapped() }
        XCTAssertEqual(timer.configuration, amrap)
        XCTAssertEqual(timer.state, .countdown)
    }

    func testRestoredWorkoutResumesFromSavedElapsedTime() {
        let configuration = TimerConfiguration(timerType: .forTime, numSets: 2)
        let savedWorkout = WorkoutState(
            configuration: configuration,
            state: .paused,
            elapsedSeconds: 65,
            currentSet: 2,
            roundCount: 1
        )
        let restoredViewModel = TimerViewModel(
            configuration: configuration,
            restoredState: savedWorkout
        )
        defer { restoredViewModel.resetTapped() }

        XCTAssertEqual(restoredViewModel.state, .paused)
        XCTAssertEqual(restoredViewModel.timeText, "01:05")
        XCTAssertEqual(restoredViewModel.currentSet, 2)
        XCTAssertEqual(restoredViewModel.roundCount, 1)

        restoredViewModel.resumeTapped()

        guard restoredViewModel.state == .running else {
            XCTFail("Expected Resume to enter running state, got \(restoredViewModel.state)")
            return
        }
        XCTAssertEqual(restoredViewModel.currentSet, 2)
        XCTAssertEqual(restoredViewModel.roundCount, 1)
        let clockAdvanced = expectation(description: "Clock advances past the saved time")
        let observation = restoredViewModel.$timeText
            .filter { $0 == "01:06" }
            .prefix(1)
            .sink { _ in clockAdvanced.fulfill() }
        defer { observation.cancel() }
        wait(for: [clockAdvanced], timeout: 3)
    }

    func testRoundCounting() {
        viewModel.startTapped()
        viewModel.skipCountdown() // Skip countdown to get to running

        XCTAssertEqual(viewModel.state, .running)

        // Simulate completing a round
        viewModel.completeRound()

        XCTAssertEqual(viewModel.roundCount, 1)
        XCTAssertNotNil(viewModel.lastRoundSplitTime)
    }

    func testTimerFormatting() {
        viewModel.startTapped()
        viewModel.skipCountdown()

        // Simulate 65 seconds elapsed via delegate method
        viewModel.timerDidTick(elapsed: 65.0, remaining: nil)

        // Expected format: 01:05
        XCTAssertEqual(viewModel.timeText, "01:05")
    }

    func testAMRAPCountdown() {
        // Setup AMRAP configuration (10 min)
        let amrapConfig = TimerConfiguration(
            timerType: .amrap,
            durationSeconds: 600,
            numSets: 1
        )
        let amrapVM = TimerViewModel(configuration: amrapConfig)

        // Initial state should show total duration
        XCTAssertEqual(amrapVM.timeText, "10:00")

        amrapVM.startTapped()
        amrapVM.skipCountdown()

        // Simulate 1 min elapsed (9 min remaining)
        amrapVM.timerDidTick(elapsed: 60.0, remaining: 540.0)

        XCTAssertEqual(amrapVM.timeText, "09:00")
        XCTAssertEqual(amrapVM.elapsedTimeText, "01:00")
    }

    func testReset() {
        viewModel.startTapped()
        viewModel.skipCountdown()
        viewModel.completeRound()
        viewModel.pauseTapped()
        viewModel.resetTapped()

        XCTAssertEqual(viewModel.state, .idle)
        XCTAssertEqual(viewModel.timeText, "00:00")
        XCTAssertEqual(viewModel.roundCount, 0)
    }
}

private final class FinishHarness {
    private final class Clock {
        var time = Date(timeIntervalSinceReferenceDate: 0)
    }

    private let clock = Clock()
    private let suiteName = "RxTimer.FinishHarness.\(UUID())"
    private let defaults: UserDefaults
    private let engine: TimerEngine
    private let persistence = PersistenceController(inMemory: true)
    private var results: [WorkoutSummaryData] = []
    private var observation: AnyCancellable?
    let timer: TimerViewModel

    init(configuration: TimerConfiguration) {
        defaults = UserDefaults(suiteName: suiteName)!
        engine = TimerEngine(configuration: configuration, restoredState: nil, now: { [clock] in clock.time })
        timer = TimerViewModel(
            configuration: configuration,
            stateManager: WorkoutStateManager(userDefaults: defaults),
            persistence: persistence,
            engine: engine
        )
        observation = timer.$result.compactMap { $0 }.sink { [weak self] in self?.results.append($0) }
    }

    deinit {
        timer.resetTapped()
        defaults.removePersistentDomain(forName: suiteName)
    }

    func startAfterCountdown() {
        timer.startTapped()
        XCTAssertEqual(timer.state, .countdown)
        advance(by: 10)
        XCTAssertEqual(timer.state, .running)
    }

    func advance(by seconds: TimeInterval) {
        clock.time.addTimeInterval(seconds)
        engine.tick()
    }

    var savedState: WorkoutState? {
        WorkoutStateManager(userDefaults: defaults).loadState()
    }

    func enterBackground() {
        NotificationCenter.default.post(name: UIApplication.willResignActiveNotification, object: nil)
        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
    }

    func enterForeground() {
        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    func checkResult(completed: Bool, duration: TimeInterval, firstSplit: TimeInterval) throws {
        XCTAssertEqual(timer.state, .finished)
        let summary = try XCTUnwrap(results.first)
        XCTAssertEqual(summary.duration, duration)
        XCTAssertEqual(summary.wasCompleted, completed)
        XCTAssertEqual(summary.roundSplits.first?.first?.splitTime, firstSplit)
        XCTAssertEqual(results.count, 1)

        persistence.container.viewContext.reset()
        let history = persistence.fetchAllWorkouts()
        XCTAssertEqual(history.count, 1)
        let saved = try XCTUnwrap(history.first)
        XCTAssertEqual(saved.id, summary.id)
        XCTAssertEqual(saved.totalDurationSeconds, summary.duration)
        XCTAssertEqual(saved.wasCompleted, summary.wasCompleted)
        XCTAssertEqual(saved.roundSplitSets.first?.first?.splitTime, firstSplit)
    }
}

extension TimerViewModelTests {
    func testRetriesOriginalResultAfterBothSaveDestinationsFail() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data().write(to: directory)
        defer { try? FileManager.default.removeItem(at: directory) }
        var historyUnavailable = true
        let persistence = PersistenceController(inMemory: true, pendingDirectory: directory) {
            if historyUnavailable { throw CocoaError(.fileWriteUnknown) }
        }
        let config = TimerConfiguration(timerType: .forTime)
        let first = WorkoutState(configuration: config, elapsedSeconds: 70)
        let second = WorkoutState(configuration: config, elapsedSeconds: 42)
        let split = RoundSplitData(roundNumber: 1, splitTime: 20, cumulativeTime: 20, timestamp: Date())
        XCTAssertFalse(persistence.saveWorkout(first, wasCompleted: true, roundSplits: [[split]]))
        XCTAssertFalse(persistence.saveWorkout(second, wasCompleted: false))
        XCTAssertFalse(persistence.saveWorkout(WorkoutState(id: first.id, configuration: config), wasCompleted: false))
        XCTAssertTrue(persistence.fetchAllWorkouts().isEmpty)

        try FileManager.default.removeItem(at: directory)
        persistence.retryPendingWorkouts()
        XCTAssertTrue(persistence.hasFinalizedWorkout(first.id))
        XCTAssertTrue(persistence.hasFinalizedWorkout(second.id))
        XCTAssertTrue(persistence.fetchAllWorkouts().isEmpty)

        historyUnavailable = false
        persistence.retryPendingWorkouts()
        persistence.retryPendingWorkouts()
        let history = persistence.fetchAllWorkouts()
        XCTAssertEqual(history.count, 2)
        let saved = try XCTUnwrap(history.first { $0.id == first.id })
        XCTAssertEqual(saved.totalDurationSeconds, 70)
        XCTAssertTrue(saved.wasCompleted)
        XCTAssertEqual(saved.roundSplitSets.first?.first?.splitTime, 20)
        XCTAssertEqual(history.first { $0.id == second.id }?.totalDurationSeconds, 42)
    }
}

final class SummaryLayoutTests: XCTestCase {
    func testSelectedSetExcludesFutureSetsAndResetsDeltas() {
        let rounds = [[40, 50, 48], [20, 10], []].map { times in
            times.enumerated().map { RoundSplitDisplay(roundNumber: $0.offset + 1, splitTime: Double($0.element)) }
        }
        let data = WorkoutSummaryData(configuration: .init(timerType: .amrap, numSets: 3),
            duration: 168, repCount: 0, roundCount: 2, wasCompleted: false, roundSplits: rounds,
            setDurations: [.init(setNumber: 1, workingTime: 138, restTime: 0),
                           .init(setNumber: 2, workingTime: 30, restTime: 0)])
        XCTAssertEqual(data.recordedSets, [1, 2])
        XCTAssertEqual(data.loggedRounds, 5)
        let first = SummarySplits(rounds: data.splits(in: 1))
        let second = SummarySplits(rounds: data.splits(in: 2))
        XCTAssertEqual(first.average, 46)
        XCTAssertEqual(first.delta(at: 1), 10)
        XCTAssertEqual(first.delta(at: 2), -2)
        XCTAssertNil(second.delta(at: 0))
        XCTAssertEqual(second.average, 15)
        XCTAssertEqual(second.delta(at: 1), -10)
        XCTAssertNil(SummarySplits(rounds: []).average)
    }

    func testPartialIntervalsDoNotCarryAcrossSets() {
        let data = WorkoutSummaryData(configuration: .init(timerType: .emom, numIntervals: 4,
            intervalDurationSeconds: 30, numSets: 2), duration: 160, repCount: 0,
            roundCount: 0, wasCompleted: false, roundSplits: [],
            setDurations: [.init(setNumber: 1, workingTime: 50, restTime: 30),
                           .init(setNumber: 2, workingTime: 80, restTime: 0)])
        XCTAssertEqual(data.elapsedIntervals, 3)
    }
}
