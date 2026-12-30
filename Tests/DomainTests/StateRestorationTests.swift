import CoreData
import XCTest
@testable import WorkoutTimer

final class StateRestorationTests: XCTestCase {

    var stateManager: WorkoutStateManager!

    override func setUp() {
        super.setUp()
        stateManager = WorkoutStateManager.shared
        // Clear any existing state
        stateManager.clearState()
    }

    override func tearDown() {
        stateManager.clearState()
        super.tearDown()
    }

    // MARK: - Basic Save/Load Tests

    func testRecoveredWorkoutPreservesSplitsAndSetDurationsThroughFinish() throws {
        let configuration = TimerConfiguration(
            timerType: .forTime,
            numSets: 2,
            restDurationSeconds: 30
        )
        let completedSetSplits: [RoundSplitData]
        let completedSetDuration: SetDuration
        let splitBeforeRestart: TimeInterval

        do {
            let original = TimerViewModel(configuration: configuration, stateManager: stateManager)
            original.startTapped()
            original.skipCountdown()
            original.completeRound()
            original.completeSetTapped()
            XCTAssertEqual(original.state, .resting)
            original.skipRest()

            XCTAssertEqual(original.currentSet, 2)
            completedSetSplits = original.allRounds[0]
            XCTAssertEqual(completedSetSplits.map(\.roundNumber), [1])
            completedSetDuration = try XCTUnwrap(original.getSetDurations().first)
            XCTAssertGreaterThan(completedSetDuration.workingTime, 0)
            XCTAssertGreaterThan(completedSetDuration.restTime, 0)

            original.completeRound()
            splitBeforeRestart = try XCTUnwrap(original.lastRoundSplitTime)
            original.pauseTapped()
        }

        let reloadManager = WorkoutStateManager()
        let savedWorkout = try XCTUnwrap(reloadManager.loadState())
        XCTAssertEqual(savedWorkout.state, .paused)
        XCTAssertEqual(savedWorkout.currentSet, 2)
        XCTAssertEqual(savedWorkout.roundCount, 1)

        let recovered = TimerViewModel(
            configuration: savedWorkout.configuration,
            restoredState: savedWorkout,
            stateManager: reloadManager
        )
        recovered.resumeTapped()
        XCTAssertEqual(recovered.state, .running)
        recovered.completeRound()
        let splitAfterRestart = try XCTUnwrap(recovered.lastRoundSplitTime)
        recovered.completeSetTapped()
        XCTAssertEqual(recovered.state, .finished)

        XCTAssertEqual(recovered.allRounds[0].map(\.roundNumber), [1], "Set one should retain its logged round")
        XCTAssertEqual(recovered.allRounds[0].map(\.splitTime), completedSetSplits.map(\.splitTime))
        XCTAssertEqual(recovered.getSetDurations().first { $0.setNumber == 1 }, completedSetDuration)
        XCTAssertEqual(recovered.allRounds[1].map(\.roundNumber), [1, 2])
        XCTAssertEqual(recovered.allRounds[1].map(\.splitTime), [splitBeforeRestart, splitAfterRestart])
    }

    func testLoadsLegacySnapshotWithoutWorkoutProgress() throws {
        let timestamp = ISO8601DateFormatter().string(from: Date())
        let legacyJSON = """
        {
            "id": "00000000-0000-0000-0000-000000000001",
            "configuration": { "timerType": "FT", "numSets": 2 },
            "state": "paused",
            "startTimestamp": "\(timestamp)",
            "lastUpdateTimestamp": "\(timestamp)",
            "elapsedSeconds": 65,
            "accumulatedPausedSeconds": 0,
            "currentSet": 2,
            "repCount": 0,
            "roundCount": 1
        }
        """
        UserDefaults.standard.set(Data(legacyJSON.utf8), forKey: "com.workoutTimer.activeWorkoutState")

        let loaded = try XCTUnwrap(stateManager.loadState())
        XCTAssertEqual(loaded.configuration.timerType, .forTime)
        XCTAssertEqual(loaded.state, .paused)
        XCTAssertEqual(loaded.elapsedSeconds, 65)
        XCTAssertEqual(loaded.currentSet, 2)
        XCTAssertEqual(loaded.roundCount, 1)
        XCTAssertNil(loaded.progress)
    }

    func testRecoveringDuringRestContinuesToNextSet() throws {
        let configuration = TimerConfiguration(timerType: .forTime, numSets: 2, restDurationSeconds: 30)
        let original = TimerViewModel(configuration: configuration, stateManager: stateManager)
        original.startTapped()
        original.skipCountdown()
        original.completeRound()
        original.completeSetTapped()
        let snapshot = stateManager.loadState()
        original.resetTapped()

        let recovered = TimerViewModel(
            configuration: configuration,
            restoredState: try XCTUnwrap(snapshot),
            stateManager: stateManager
        )
        defer { recovered.resetTapped() }
        XCTAssertEqual(recovered.state, .paused)
        recovered.resumeTapped()
        XCTAssertEqual(recovered.state, .resting)
        recovered.skipRest()

        XCTAssertEqual(recovered.state, .running)
        XCTAssertEqual(recovered.currentSet, 2)
        XCTAssertEqual(recovered.roundCount, 0)
        XCTAssertEqual(recovered.allRounds[0].map(\.roundNumber), [1])
        XCTAssertEqual(recovered.getSetDurations().map(\.setNumber), [1])
    }

    func testSaveAndLoadState() {
        let config = TimerConfiguration(timerType: .amrap, durationSeconds: 300)
        let originalState = WorkoutState(
            configuration: config,
            state: .running,
            elapsedSeconds: 45.0,
            currentSet: 1,
            repCount: 10,
            roundCount: 3
        )

        // Save state
        stateManager.saveState(originalState)

        // Load state
        let loadedState = stateManager.loadState()

        XCTAssertNotNil(loadedState)
        XCTAssertEqual(loadedState?.configuration.timerType, .amrap)
        XCTAssertEqual(loadedState?.elapsedSeconds, 45.0)
        XCTAssertEqual(loadedState?.repCount, 10)
        XCTAssertEqual(loadedState?.roundCount, 3)
        XCTAssertEqual(loadedState?.state, .running)
    }

    func testClearState() {
        let config = TimerConfiguration(timerType: .forTime, timeCapSeconds: 600)
        let state = WorkoutState(configuration: config, state: .running)

        stateManager.saveState(state)
        XCTAssertNotNil(stateManager.loadState())

        stateManager.clearState()
        XCTAssertNil(stateManager.loadState())
    }

    func testLoadStateReturnsNilWhenNothingSaved() {
        let loadedState = stateManager.loadState()
        XCTAssertNil(loadedState)
    }

    // MARK: - Expiry Tests

    func testFreshStateShouldLoad() {
        let config = TimerConfiguration(timerType: .amrap, durationSeconds: 300)
        let state = WorkoutState(
            configuration: config,
            state: .paused,
            lastUpdateTimestamp: Date() // Current time
        )

        stateManager.saveState(state)

        let loadedState = stateManager.loadState()
        XCTAssertNotNil(loadedState, "Fresh state should load successfully")
    }

    func testExpiredStateShouldReturnNil() {
        let config = TimerConfiguration(timerType: .amrap, durationSeconds: 300)

        // Create a state that's 2 hours old (expired)
        let twoHoursAgo = Date().addingTimeInterval(-7200)
        let expiredState = WorkoutState(
            configuration: config,
            state: .paused,
            lastUpdateTimestamp: twoHoursAgo
        )

        stateManager.saveState(expiredState)

        let loadedState = stateManager.loadState()
        XCTAssertNil(loadedState, "Expired state (>1 hour) should return nil")
    }

    func testExpiredWorkoutArchivesElapsedWorkRestAndLoggedSplits() throws {
        let suite = "RxTimer.Expiry.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let persistence = PersistenceController(inMemory: true)
        let manager = WorkoutStateManager(userDefaults: defaults, persistence: persistence)
        let config = TimerConfiguration(timerType: .emom, numIntervals: 3, intervalDurationSeconds: 20, numSets: 2, restDurationSeconds: 25)
        let split = RoundSplitData(roundNumber: 1, splitTime: 20, cumulativeTime: 20, timestamp: Date())
        let old = Date().addingTimeInterval(-7200)
        var duringRest = WorkoutState(configuration: config, state: .resting, lastUpdateTimestamp: old)
        duringRest.progress = WorkoutProgress(
            completedRoundSplits: [[split], []],
            currentSetRounds: [],
            setDurations: [SetDuration(setNumber: 1, workingTime: 60, restTime: 0)],
            restElapsed: 10
        )
        var duringWork = WorkoutState(configuration: config, state: .running, lastUpdateTimestamp: old, elapsedSeconds: 22, currentSet: 2)
        duringWork.progress = WorkoutProgress(
            completedRoundSplits: [[split], []],
            currentSetRounds: [split],
            setDurations: [SetDuration(setNumber: 1, workingTime: 60, restTime: 25)],
            restElapsed: nil
        )
        let legacy = WorkoutState(configuration: config, state: .paused, lastUpdateTimestamp: old, elapsedSeconds: 38)
        for snapshot in [duringRest, duringWork, legacy] {
            manager.saveState(snapshot)
            XCTAssertNil(manager.loadState())
            XCTAssertNil(manager.loadState())
        }
        let history = persistence.fetchAllWorkouts()
        XCTAssertEqual(history.count, 3)
        XCTAssertTrue(history.allSatisfy { !$0.wasCompleted })
        let restRecord = try XCTUnwrap(history.first { $0.id == duringRest.id })
        XCTAssertEqual(restRecord.totalDurationSeconds, 70)
        XCTAssertEqual(restRecord.roundSplitSets.first?.map(\.splitTime), [20])
        let workRecord = try XCTUnwrap(history.first { $0.id == duringWork.id })
        XCTAssertEqual(workRecord.totalDurationSeconds, 107)
        XCTAssertEqual(workRecord.roundSplitSets.map { $0.map(\.splitTime) }, [[20], [20]])
        XCTAssertEqual(history.first { $0.id == legacy.id }?.totalDurationSeconds, 38)
    }

    func testStateJustUnderExpiryThreshold() {
        let config = TimerConfiguration(timerType: .forTime, timeCapSeconds: 600)

        // Create a state that's 59 minutes old (just under 1 hour)
        let fiftyNineMinutesAgo = Date().addingTimeInterval(-3540)
        let recentState = WorkoutState(
            configuration: config,
            state: .paused,
            lastUpdateTimestamp: fiftyNineMinutesAgo
        )

        stateManager.saveState(recentState)

        let loadedState = stateManager.loadState()
        XCTAssertNotNil(loadedState, "State just under expiry threshold should load")
    }

    // MARK: - Multi-Set State Tests

    func testSaveAndLoadMultiSetState() {
        let config = TimerConfiguration(
            timerType: .amrap,
            durationSeconds: 300,
            numSets: 3,
            restDurationSeconds: 60
        )
        let state = WorkoutState(
            configuration: config,
            state: .resting,
            elapsedSeconds: 150.0,
            currentSet: 2,
            roundCount: 5
        )

        stateManager.saveState(state)

        let loadedState = stateManager.loadState()
        XCTAssertEqual(loadedState?.currentSet, 2)
        XCTAssertEqual(loadedState?.state, .resting)
        XCTAssertEqual(loadedState?.configuration.numSets, 3)
        XCTAssertEqual(loadedState?.configuration.restDurationSeconds, 60)
    }

    // MARK: - EMOM State Tests

    func testSaveAndLoadEMOMState() {
        let config = TimerConfiguration(
            timerType: .emom,
            numIntervals: 10,
            intervalDurationSeconds: 60
        )
        let state = WorkoutState(
            configuration: config,
            state: .running,
            elapsedSeconds: 185.0,
            currentInterval: 4
        )

        stateManager.saveState(state)

        let loadedState = stateManager.loadState()
        XCTAssertEqual(loadedState?.currentInterval, 4)
        XCTAssertEqual(loadedState?.configuration.timerType, .emom)
        XCTAssertEqual(loadedState?.configuration.numIntervals, 10)
    }

    // MARK: - Error Handling Tests

    func testCorruptedDataReturnsNil() {
        // Manually write corrupted data to UserDefaults
        UserDefaults.standard.set("corrupted data".data(using: .utf8), forKey: "com.workoutTimer.activeWorkoutState")

        let loadedState = stateManager.loadState()
        XCTAssertNil(loadedState, "Corrupted data should return nil and be cleared")

        // Verify corrupted data was cleared
        let secondAttempt = stateManager.loadState()
        XCTAssertNil(secondAttempt)
    }

    // MARK: - Persistence Across Operations Tests

    func testMultipleSavesOverwrite() {
        let config = TimerConfiguration(timerType: .amrap, durationSeconds: 300)

        let state1 = WorkoutState(configuration: config, state: .running, elapsedSeconds: 10.0)
        stateManager.saveState(state1)

        let state2 = WorkoutState(configuration: config, state: .paused, elapsedSeconds: 25.0)
        stateManager.saveState(state2)

        let loadedState = stateManager.loadState()
        XCTAssertEqual(loadedState?.elapsedSeconds, 25.0, "Latest save should overwrite previous")
        XCTAssertEqual(loadedState?.state, .paused)
    }

    // MARK: - All Timer Types Tests

    func testForTimeStateRestoration() {
        let config = TimerConfiguration(timerType: .forTime, timeCapSeconds: 1200)
        let state = WorkoutState(
            configuration: config,
            state: .running,
            elapsedSeconds: 456.7,
            repCount: 42
        )

        stateManager.saveState(state)
        let loadedState = stateManager.loadState()

        XCTAssertEqual(loadedState?.configuration.timerType, .forTime)
        XCTAssertEqual(loadedState?.repCount, 42)
        XCTAssertEqual(loadedState?.elapsedSeconds, 456.7)
    }

    func testAMRAPStateRestoration() {
        let config = TimerConfiguration(timerType: .amrap, durationSeconds: 600)
        let state = WorkoutState(
            configuration: config,
            state: .running,
            elapsedSeconds: 234.5,
            roundCount: 8
        )

        stateManager.saveState(state)
        let loadedState = stateManager.loadState()

        XCTAssertEqual(loadedState?.configuration.timerType, .amrap)
        XCTAssertEqual(loadedState?.roundCount, 8)
        XCTAssertEqual(loadedState?.configuration.durationSeconds, 600)
    }

    // MARK: - Edge Cases

    func testStateWithZeroElapsedTime() {
        let config = TimerConfiguration(timerType: .forTime, timeCapSeconds: 600)
        let state = WorkoutState(
            configuration: config,
            state: .idle,
            elapsedSeconds: 0.0
        )

        stateManager.saveState(state)
        let loadedState = stateManager.loadState()

        XCTAssertEqual(loadedState?.elapsedSeconds, 0.0)
        XCTAssertEqual(loadedState?.state, .idle)
    }

    func testStateWithLargeElapsedTime() {
        let config = TimerConfiguration(timerType: .forTime, timeCapSeconds: 7200)
        let state = WorkoutState(
            configuration: config,
            state: .running,
            elapsedSeconds: 5432.1 // ~90 minutes
        )

        stateManager.saveState(state)
        let loadedState = stateManager.loadState()

        XCTAssertEqual(loadedState?.elapsedSeconds, 5432.1)
    }

    // MARK: - Thread Safety Tests

    func testConcurrentSaveOperations() {
        let config = TimerConfiguration(timerType: .amrap, durationSeconds: 300)
        let expectation = self.expectation(description: "Concurrent saves")
        expectation.expectedFulfillmentCount = 10

        DispatchQueue.concurrentPerform(iterations: 10) { index in
            let state = WorkoutState(
                configuration: config,
                state: .running,
                elapsedSeconds: Double(index) * 10.0
            )
            stateManager.saveState(state)
            expectation.fulfill()
        }

        wait(for: [expectation], timeout: 5.0)

        // Should have saved one of the states successfully
        let loadedState = stateManager.loadState()
        XCTAssertNotNil(loadedState)
    }
}

extension StateRestorationTests {
    func testManualTransitionSurvivesRealReloadAndExpiresOnce() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = PersistenceController(inMemory: true)
        let config = TimerConfiguration(timerType: .forTime, numSets: 2, restDurationSeconds: 2)
        var time = Date()
        func reload() -> (TimerViewModel, TimerEngine) {
            let manager = WorkoutStateManager(userDefaults: defaults, persistence: store)
            let saved = manager.loadState()
            let engine = TimerEngine(configuration: config, restoredState: saved, now: { time })
            let vm = TimerViewModel(configuration: config, restoredState: saved,
                                    stateManager: manager, persistence: store, engine: engine)
            return (vm, engine)
        }
        let (original, first) = reload()
        original.startTapped()
        original.skipCountdown()
        time.addTimeInterval(10)
        original.completeRound()
        original.requestManualFinish()
        first.suspendDisplayUpdates()
        time.addTimeInterval(3)
        let (resumed, second) = reload()
        XCTAssertEqual(resumed.currentSet, 2)
        resumed.undoManualFinish()
        XCTAssertEqual(resumed.currentSet, 1)
        XCTAssertEqual(resumed.roundCount, 1)
        XCTAssertEqual(resumed.getCurrentElapsed(), 13, accuracy: 0.001)
        resumed.requestManualFinish()
        resumed.skipRest()
        time.addTimeInterval(7)
        resumed.requestManualFinish()
        second.suspendDisplayUpdates()
        XCTAssertEqual(resumed.pendingFinishSets?.map(\.workingTime), [13, 7])
        XCTAssertTrue(store.fetchAllWorkouts().isEmpty)
        time.addTimeInterval(5)
        let (final, _) = reload()
        let result = try XCTUnwrap(final.result)
        XCTAssertEqual(result.duration, 20, accuracy: 0.001)
        XCTAssertEqual(result.roundSplits.map { $0.map(\.splitTime) }, [[10, 3], [7]])
        XCTAssertEqual(store.fetchAllWorkouts().first?.savedSummary?.roundSplits, result.roundSplits)
        final.requestManualFinish()
        XCTAssertEqual(store.fetchAllWorkouts().map(\.id), [result.id])
    }
}

extension StateRestorationTests {
    func testMigrateLegacyHistoryAndPreserveSetClocks() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("history.sqlite")
        let bundle = try XCTUnwrap(Bundle.main.url(forResource: "WorkoutTimer", withExtension: "momd"))
        let oldModel = try XCTUnwrap(NSManagedObjectModel(contentsOf: bundle.appendingPathComponent("WorkoutTimer.mom")))
        let previous = UUID()
        do {
            let coordinator = NSPersistentStoreCoordinator(managedObjectModel: oldModel)
            let store = try coordinator.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: nil, at: url)
            let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
            context.persistentStoreCoordinator = coordinator
            let entity = try XCTUnwrap(oldModel.entitiesByName["Workout"])
            let row = NSManagedObject(entity: entity, insertInto: context)
            row.setValue(previous, forKey: "id")
            row.setValue(true, forKey: "wasCompleted")
            row.setValue(Date(), forKey: "timestamp")
            row.setValue("FT", forKey: "timerType")
            row.setValue(75.0, forKey: "totalDurationSeconds")
            try context.save()
            try coordinator.remove(store)
        }
        let history = PersistenceController(storeURL: url, pendingDirectory: folder.appendingPathComponent("pending"))
        defer {
            let coordinator = history.container.persistentStoreCoordinator
            for store in coordinator.persistentStores { try? coordinator.remove(store) }
        }
        let old = try XCTUnwrap(history.fetchAllWorkouts().first)
        XCTAssertEqual(old.id, previous)
        XCTAssertEqual(old.totalDurationSeconds, 75)
        XCTAssertTrue(old.setDurationDetails.isEmpty)
        XCTAssertNil(old.savedSummary)
        XCTAssertNil(old.repeatConfiguration)
        let config = TimerConfiguration(timerType: .amrap, durationSeconds: 30, numSets: 3, restDurationSeconds: 10)
        var clock = Date()
        let engine = TimerEngine(configuration: config, restoredState: nil, now: { clock })
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let manager = WorkoutStateManager(userDefaults: defaults, persistence: history)
        let vm = TimerViewModel(configuration: config, stateManager: manager, persistence: history, engine: engine)
        vm.startTapped()
        vm.skipCountdown()
        clock.addTimeInterval(12)
        vm.completeRound()
        clock.addTimeInterval(3)
        vm.requestManualFinish()
        clock.addTimeInterval(4)
        vm.skipRest()
        clock.addTimeInterval(30)
        engine.tick()
        clock.addTimeInterval(10)
        engine.tick()
        clock.addTimeInterval(30)
        engine.tick()
        let result = try XCTUnwrap(vm.result)
        let saved = try XCTUnwrap(history.fetchAllWorkouts().first { $0.id == result.id })
        XCTAssertFalse(result.wasCompleted)
        XCTAssertEqual(saved.wasCompleted, result.wasCompleted)
        XCTAssertEqual(saved.totalDurationSeconds, 89)
        XCTAssertEqual(saved.setDurationDetails, result.setDurations)
        XCTAssertEqual(saved.setDurationDetails.map(\.restTime), [4, 10, 0])
        let summary = try XCTUnwrap(saved.savedSummary)
        XCTAssertEqual(summary.id, result.id)
        XCTAssertEqual(summary.configuration, config)
        XCTAssertEqual(summary.duration, result.duration)
        XCTAssertEqual(summary.loggedRounds, 2)
        XCTAssertEqual(summary.roundSplits, result.roundSplits)
        XCTAssertEqual(summary.setDurations, result.setDurations)
        XCTAssertEqual(saved.roundSplitSets.map(\.count), [2, 0, 0])
    }
}

extension StateRestorationTests {
    func testFinishDuringRecoveredRestCanBeUndoneWithoutDuplicatingWork() throws {
        let config = TimerConfiguration(timerType: .forTime, numSets: 2, restDurationSeconds: 30)
        var clock = Date()
        var snapshot = WorkoutState(configuration: config, state: .resting, lastUpdateTimestamp: clock)
        snapshot.progress = WorkoutProgress(
            completedRoundSplits: [[], []], currentSetRounds: [],
            setDurations: [SetDuration(setNumber: 1, workingTime: 60, restTime: 0)],
            restElapsed: 10
        )
        stateManager.saveState(snapshot)
        let saved = try XCTUnwrap(stateManager.loadState())
        let store = PersistenceController(inMemory: true)
        let engine = TimerEngine(configuration: config, restoredState: saved, now: { clock })
        let vm = TimerViewModel(configuration: config, restoredState: saved,
                                stateManager: stateManager, persistence: store, engine: engine)
        vm.requestManualFinish(endEntireWorkout: true)
        XCTAssertEqual(vm.pendingFinishSets?.map(\.workingTime), [60])
        clock.addTimeInterval(2)
        vm.undoManualFinish()
        XCTAssertNil(vm.pendingFinishSets)
        XCTAssertEqual(vm.state, .paused)
        XCTAssertEqual(engine.restElapsedForRecovery, 10)
        XCTAssertTrue(store.fetchAllWorkouts().isEmpty)
        vm.requestManualFinish(endEntireWorkout: true)
        clock.addTimeInterval(5)
        engine.tick()
        let result = try XCTUnwrap(vm.result)
        XCTAssertFalse(result.wasCompleted)
        XCTAssertEqual(result.duration, 70)
        XCTAssertEqual(result.setDurations.map(\.restTime), [10])
        XCTAssertEqual(store.fetchAllWorkouts().map(\.id), [result.id])
    }
}

extension StateRestorationTests {
    func testHistoryReopensOriginalConfigurationsAndCountsOnlyRecordedIntervals() throws {
        let store = PersistenceController(inMemory: true)
        for config in [
            TimerConfiguration(timerType: .forTime),
            TimerConfiguration(timerType: .forTime, timeCapSeconds: 900),
            TimerConfiguration(timerType: .emom, numIntervals: 20, intervalDurationSeconds: 45,
                               numSets: 3, restDurationSeconds: 60)
        ] {
            var state = WorkoutState(configuration: config, elapsedSeconds: 110)
            let set = SetDuration(setNumber: 1, workingTime: 110, restTime: 0)
            let rounds = Array(repeating: [RoundSplitData](), count: config.numSets)
            state.progress = WorkoutProgress(completedRoundSplits: rounds, currentSetRounds: [],
                                             setDurations: [set], restElapsed: nil)
            XCTAssertTrue(store.saveWorkout(state, wasCompleted: false, roundSplits: rounds))
            let record = try XCTUnwrap(store.fetchAllWorkouts().first { $0.id == state.id })
            let summary = try XCTUnwrap(record.savedSummary)
            XCTAssertEqual(summary.configuration, config)
            XCTAssertEqual(summary.recordedSets, [1])
            XCTAssertEqual(summary.elapsedIntervals, config.timerType == .emom ? 2 : 0)
            XCTAssertFalse(summary.wasCompleted)
        }
    }
}

extension StateRestorationTests {
    func testPauseRestAcrossModesAndReload() throws {
        for mode in TimerType.allCases {
            var now = Date()
            let config = TimerConfiguration(timerType: mode, durationSeconds: 60, numIntervals: 1,
                                            intervalDurationSeconds: 60, numSets: 2, restDurationSeconds: 30)
            let engine = TimerEngine(configuration: config, restoredState: nil, now: { now })
            let vm = TimerViewModel(configuration: config, stateManager: stateManager, engine: engine)
            defer { vm.resetTapped() }
            vm.startTapped()
            vm.skipCountdown()
            now.addTimeInterval(10)
            vm.completeSetTapped()
            XCTAssertEqual(vm.state, .resting)
            now.addTimeInterval(7.25)
            vm.pauseTapped()
            now.addTimeInterval(90)
            engine.tick()
            XCTAssertEqual(vm.state, .paused)
            XCTAssertEqual(vm.restTimeText, "00:23")
            let saved = try XCTUnwrap(stateManager.loadState())
            XCTAssertEqual(saved.progress?.restElapsed, 7.25)
            let restored = TimerEngine(configuration: config, restoredState: saved, now: { now })
            let resumed = TimerViewModel(configuration: config, restoredState: saved,
                                         stateManager: stateManager, engine: restored)
            defer { resumed.resetTapped() }
            XCTAssertEqual(resumed.restTimeText, "00:23")
            resumed.resumeTapped()
            XCTAssertEqual(resumed.restTimeText, "00:23")
            now.addTimeInterval(22)
            restored.tick()
            XCTAssertEqual(resumed.state, .resting)
            now.addTimeInterval(0.75)
            restored.tick()
            XCTAssertEqual(resumed.state, .running)
            XCTAssertEqual(resumed.currentSet, 2)
            XCTAssertEqual(resumed.getSetDurations().map(\.restTime), [30])
        }
    }
}

extension StateRestorationTests {
    func testEndEarlyDuringLiveRestSurvivesReloadAndPreservesSplits() throws {
        var now = Date()
        let config = TimerConfiguration(timerType: .forTime, numSets: 3, restDurationSeconds: 30)
        let store = PersistenceController(inMemory: true)
        let engine = TimerEngine(configuration: config, restoredState: nil, now: { now })
        let vm = TimerViewModel(configuration: config, stateManager: stateManager, persistence: store, engine: engine)
        defer { vm.resetTapped() }
        vm.startTapped()
        vm.skipCountdown()
        XCTAssertTrue(vm.canEndEarly)
        now.addTimeInterval(10)
        vm.completeRound()
        now.addTimeInterval(15)
        vm.requestManualFinish()
        XCTAssertTrue(vm.canEndEarly)
        now.addTimeInterval(2)
        vm.requestManualFinish(endEntireWorkout: true)
        XCTAssertFalse(vm.canEndEarly)
        XCTAssertEqual(vm.pendingFinishSets?.count, 1)
        engine.suspendDisplayUpdates()
        let saved = try XCTUnwrap(stateManager.loadState())
        now.addTimeInterval(2)
        let recovered = TimerEngine(configuration: config, restoredState: saved, now: { now })
        let restored = TimerViewModel(configuration: config, restoredState: saved,
                                      stateManager: stateManager, persistence: store, engine: recovered)
        defer { restored.resetTapped() }
        restored.undoManualFinish()
        XCTAssertEqual(restored.state, .resting)
        XCTAssertEqual(restored.restTimeText, "00:26")
        XCTAssertTrue(store.fetchAllWorkouts().isEmpty)
        restored.requestManualFinish(endEntireWorkout: true)
        restored.confirmWorkout()
        XCTAssertNil(restored.result)
        now.addTimeInterval(5)
        recovered.tick()
        restored.confirmWorkout()
        let summary = try XCTUnwrap(restored.result)
        XCTAssertFalse(summary.wasCompleted)
        XCTAssertEqual(summary.duration, 29)
        XCTAssertEqual(summary.setDurations.map(\.restTime), [4])
        XCTAssertEqual(summary.loggedRounds, 2)
        let history = store.fetchAllWorkouts()
        XCTAssertEqual(history.map(\.id), [summary.id])
        XCTAssertEqual(history.first?.savedSummary?.roundSplits, summary.roundSplits)
        XCTAssertEqual(history.first?.totalDurationSeconds, summary.duration)
    }

    func testEndEarlyUndoAcrossRestDeadlineStartsFinalSetOnTime() {
        var now = Date()
        let config = TimerConfiguration(timerType: .forTime, numSets: 2, restDurationSeconds: 30)
        let engine = TimerEngine(configuration: config, restoredState: nil, now: { now })
        let vm = TimerViewModel(configuration: config, stateManager: stateManager, engine: engine)
        defer { vm.resetTapped() }
        vm.startTapped()
        vm.skipCountdown()
        now.addTimeInterval(10)
        vm.completeSetTapped()
        now.addTimeInterval(29)
        vm.requestManualFinish(endEntireWorkout: true)
        now.addTimeInterval(3)
        vm.undoManualFinish()
        XCTAssertEqual(vm.state, .running)
        XCTAssertEqual(vm.currentSet, 2)
        XCTAssertFalse(vm.canEndEarly)
        XCTAssertEqual(vm.getSetDurations().map(\.restTime), [30])
        XCTAssertEqual(engine.getCurrentElapsed(), 2)
    }
}

extension StateRestorationTests {
    func testCountdownNeverRestoresOrArchives() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = PersistenceController(inMemory: true)
        let config = TimerConfiguration(timerType: .forTime)
        for phase in [TimerState.countdown, .countdownPaused] {
            for age in [0.0, 7200.0] {
                let snapshot = WorkoutState(configuration: config, state: phase,
                                            lastUpdateTimestamp: Date().addingTimeInterval(-age))
                WorkoutStateManager(userDefaults: defaults, persistence: store).saveState(snapshot)
                let reader = WorkoutStateManager(userDefaults: defaults, persistence: store)
                XCTAssertNil(reader.loadState())
                XCTAssertNil(defaults.data(forKey: "com.workoutTimer.activeWorkoutState"))
                XCTAssertTrue(store.fetchAllWorkouts().isEmpty)
            }
        }
    }
}

extension StateRestorationTests {
    func testUnavailableHistoryRetryPreservesWorkouts() throws {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: folder) }
        let url = folder.appendingPathComponent("history.sqlite")
        let pending = folder.appendingPathComponent("pending")
        let state = WorkoutState(configuration: TimerConfiguration(timerType: .forTime),
                                 state: .finished, elapsedSeconds: 45)
        do {
            let original = PersistenceController(storeURL: url, pendingDirectory: pending)
            XCTAssertTrue(original.saveWorkout(state, wasCompleted: true))
            let coordinator = original.container.persistentStoreCoordinator
            try coordinator.remove(XCTUnwrap(coordinator.persistentStores.first))
        }

        // Stand in for an unreadable database without damaging the good fixture.
        let backup = folder.appendingPathComponent("saved.sqlite")
        try files.moveItem(at: url, to: backup)
        let unreadable = Data(repeating: 0x41, count: 4096)
        try unreadable.write(to: url)
        let history = PersistenceController(storeURL: url, pendingDirectory: pending)
        let coordinator = history.container.persistentStoreCoordinator
        XCTAssertTrue(history.storeUnavailable)
        history.retryLoadingHistory()
        XCTAssertTrue(history.storeUnavailable)
        XCTAssertTrue(coordinator.persistentStores.isEmpty)
        XCTAssertEqual(try Data(contentsOf: url), unreadable)

        try files.removeItem(at: url)
        try files.moveItem(at: backup, to: url)
        history.retryLoadingHistory()
        history.retryLoadingHistory()
        XCTAssertFalse(history.storeUnavailable)
        XCTAssertEqual(coordinator.persistentStores.count, 1)
        let workouts = history.fetchAllWorkouts()
        XCTAssertEqual(workouts.map(\.id), [state.id])
        XCTAssertEqual(workouts.first?.totalDurationSeconds, 45)
        try coordinator.remove(XCTUnwrap(coordinator.persistentStores.first))
    }
}

extension StateRestorationTests {
    func testWallClockChangesDoNotMoveLiveDeadlines() throws {
        var wall = Date()
        var seconds: TimeInterval = 0
        let config = TimerConfiguration(timerType: .forTime, numSets: 2, restDurationSeconds: 10)
        let engine = TimerEngine(configuration: config, restoredState: nil,
                                 wallNow: { wall }, continuousSeconds: { seconds })
        let store = PersistenceController(inMemory: true)
        let vm = TimerViewModel(configuration: config, stateManager: stateManager, persistence: store, engine: engine)
        defer { vm.resetTapped() }
        vm.startTapped()
        seconds = 4
        wall.addTimeInterval(3600)
        engine.tick()
        XCTAssertEqual(vm.state, .countdown)
        XCTAssertEqual(vm.countdownText, "6")
        vm.skipCountdown()
        seconds = 14
        wall.addTimeInterval(-7200)
        engine.tick()
        XCTAssertEqual(vm.timeText, "00:10")
        XCTAssertEqual(engine.getCurrentElapsed(), 10)
        vm.pauseTapped()
        seconds += 6
        vm.resumeTapped()
        seconds += 5
        vm.requestManualFinish()
        XCTAssertEqual(vm.state, .resting)
        engine.suspendDisplayUpdates()
        wall.addTimeInterval(10000)
        seconds += 8
        engine.reconcileForeground()
        XCTAssertEqual(vm.restTimeText, "00:02")
        seconds += 2
        engine.tick()
        XCTAssertEqual(vm.currentSet, 2)
        seconds += 7
        vm.requestManualFinish()
        wall.addTimeInterval(-20000)
        seconds += 0.5
        vm.confirmWorkout()
        XCTAssertNil(vm.result)
        seconds += 4.5
        engine.tick()
        engine.tick()
        let result = try XCTUnwrap(vm.result)
        XCTAssertEqual(result.duration, 32)
        XCTAssertEqual(result.setDurations.map(\.workingTime), [15, 7])
        XCTAssertEqual(result.setDurations.map(\.restTime), [10, 0])
        XCTAssertEqual(store.fetchAllWorkouts().map(\.id), [result.id])
    }
}

extension StateRestorationTests {
    func testFinishRecoveryUsesWallDateThenResumesContinuousTime() throws {
        var wall = Date()
        var seconds: TimeInterval = 100
        let config = TimerConfiguration(timerType: .forTime)
        let store = PersistenceController(inMemory: true)
        func makeEngine(_ snapshot: WorkoutState?) -> TimerEngine {
            TimerEngine(configuration: config, restoredState: snapshot,
                        wallNow: { wall }, continuousSeconds: { seconds })
        }
        let engine = makeEngine(nil)
        let first = TimerViewModel(configuration: config, stateManager: stateManager, persistence: store, engine: engine)
        defer { first.resetTapped() }
        first.startTapped()
        first.skipCountdown()
        seconds += 12
        wall.addTimeInterval(3600)
        first.requestManualFinish()
        engine.suspendDisplayUpdates()
        let saved = try XCTUnwrap(stateManager.loadState())
        XCTAssertEqual(saved.manualTransition?.date, wall)
        wall.addTimeInterval(2)
        seconds = 0
        let recovered = makeEngine(saved)
        let vm = TimerViewModel(configuration: config, restoredState: saved,
                                stateManager: stateManager, persistence: store, engine: recovered)
        defer { vm.resetTapped() }
        XCTAssertEqual(vm.undoSeconds, 3)
        wall.addTimeInterval(-3600)
        seconds = 3
        recovered.tick()
        XCTAssertEqual(vm.result?.duration, 12)
        XCTAssertEqual(store.fetchAllWorkouts().map(\.id), [saved.id])
    }
}
