import Foundation
import QuartzCore
import Combine

public protocol TimerEngineDelegate: AnyObject {
    func timerDidFinishManualWork(set: Int, elapsed: TimeInterval, at date: Date)
    func timerDidTick(elapsed: TimeInterval, remaining: TimeInterval?)
    func timerDidEmit(event: TimerEvent)
    func timerDidChangeState(_ state: TimerState)
}

public extension TimerEngineDelegate {
    func timerDidFinishManualWork(set: Int, elapsed: TimeInterval, at date: Date) {}
}

// MARK: - Set Duration Tracking
/// Tracks actual duration of a completed set including working time and rest time
public struct SetDuration: Codable, Equatable {
    public let setNumber: Int
    public let workingTime: TimeInterval
    public let restTime: TimeInterval
    public var endedEarly: Bool? = nil

    public var totalTime: TimeInterval {
        workingTime + restTime
    }

    public init(setNumber: Int, workingTime: TimeInterval, restTime: TimeInterval) {
        self.setNumber = setNumber
        self.workingTime = workingTime
        self.restTime = restTime
    }
}

public final class TimerEngine {
    enum Completion {
        case completed
        case endedEarly
    }
    // MARK: - Properties
    private var startInstant: Date?
    private var accumulated: TimeInterval = 0
    private var displayLink: CADisplayLink?
    private var displayUpdatesSuspended = false
    private(set) var isReconcilingForeground = false
    private var configuration: TimerConfiguration
    // Live instants share a fixed origin. Only calendar dates cross the persistence boundary.
    private let now: () -> Date
    private let wallNow: () -> Date
    var liveInstant: Date { now() }

    private func calendarDate(for instant: Date) -> Date {
        wallNow().addingTimeInterval(instant.timeIntervalSince(now()))
    }
    private(set) var currentInterval: Int = 1

    // Multi-set support
    private var currentSet: Int = 1
    private var restStartTime: Date?
    private var restAccumulated: TimeInterval = 0
    private var isRestPaused = false
    private var completedSetDurations: [SetDuration] = []
    private var currentSetWorkingTime: TimeInterval = 0

    // Countdown support
    private var countdownRemaining: TimeInterval = 10.0
    private let countdownDuration: TimeInterval = 10.0

    // EMOM interval countdown tracking
    private var emomEmittedSeconds: Set<Int> = []

    // Rest period countdown tracking
    private var restEmittedSeconds: Set<Int> = []

    public private(set) var state: TimerState = .idle
    private(set) var completion: Completion?
    public weak var delegate: TimerEngineDelegate?

    // An explicit finish freezes work at the tap. Confirmation and expiry share the same finalization path.
    struct ManualTransition: Codable {
        var timestamp: TimeInterval
        let elapsed: TimeInterval
        let set: Int
        let durations: [SetDuration]
        let paused: Bool
        let endsWorkout: Bool
        let early: Bool
        var pausedRest: TimeInterval? = nil

        var date: Date { Date(timeIntervalSinceReferenceDate: timestamp) }
        var deadline: Date { date.addingTimeInterval(5) }

        // The new confirmation button overlaps the original Finish Workout target.
        func canConfirm(at time: Date) -> Bool {
            endsWorkout && time >= date.addingTimeInterval(0.65)
        }
    }

    private(set) var pendingTransition: ManualTransition?
    var transitionForRecovery: ManualTransition? {
        guard var snapshot = pendingTransition else { return nil }
        snapshot.timestamp = calendarDate(for: snapshot.date).timeIntervalSinceReferenceDate
        return snapshot
    }

    var undoSeconds: Int {
        guard let pendingTransition else { return 0 }
        return max(0, Int(ceil(pendingTransition.deadline.timeIntervalSince(now()))))
    }

    @discardableResult
    func requestFinish(endEntireWorkout: Bool = false) -> Bool {
        let timestamp = now()
        let set = currentSet
        advance(to: timestamp)
        guard pendingTransition == nil, currentSet == set,
              state == .running || (endEntireWorkout && (state == .paused || state == .resting)) else { return false }
        let elapsed = accumulated + (state == .running ? startInstant.map { timestamp.timeIntervalSince($0) } ?? 0 : 0)
        let transition = ManualTransition(
            timestamp: timestamp.timeIntervalSinceReferenceDate, elapsed: elapsed,
            set: set, durations: completedSetDurations, paused: state == .paused,
            endsWorkout: endEntireWorkout || !shouldStartNextSet(),
            early: endEntireWorkout || configuration.timerType != .forTime,
            pausedRest: restElapsedForRecovery
        )
        applyTransition(transition)
        return true
    }

    // Recovery starts with the pre-tap snapshot and replays the original deadline.
    func recoverTransition(_ transition: ManualTransition) {
        guard transition.set == currentSet, state == .paused else { return }
        // Existing snapshots contain a wall date. A clock set back while terminated
        // must not turn a five-second confirmation into an hours-long wait.
        let age = max(0, wallNow().timeIntervalSince(transition.date))
        var transition = transition
        transition.timestamp = now().addingTimeInterval(-age).timeIntervalSinceReferenceDate
        isReconcilingForeground = true
        state = transition.paused ? .paused : .running
        applyTransition(transition)
        isReconcilingForeground = false
        suspendDisplayUpdates()
        reconcileForeground()
    }

    private func applyTransition(_ transition: ManualTransition) {
        pendingTransition = transition
        if transition.endsWorkout {
            accumulated = transition.elapsed
            startInstant = nil
            changeState(.paused)
            startDisplayLink()
        } else {
            completeSet(workingTime: transition.elapsed, isManual: true, at: transition.date)
        }
    }

    // An explicit new action accepts the preceding set, including zero-rest sets.
    func acceptSetTransition() {
        if pendingTransition?.endsWorkout == false { pendingTransition = nil }
    }

    @discardableResult
    func undoFinish(beforeRestore: () -> Void = {}) -> Bool {
        let timestamp = now()
        guard let previous = pendingTransition, timestamp < previous.deadline else {
            advance(to: timestamp)
            return false
        }
        pendingTransition = nil
        beforeRestore()
        completedSetDurations = previous.durations
        currentSet = previous.set
        accumulated = previous.elapsed
        // Like active work, live rest keeps its original deadline while Undo is available.
        if let rest = previous.pausedRest, !previous.paused {
            startInstant = nil
            restAccumulated = rest
            restStartTime = previous.date
            isRestPaused = false
            suspendDisplayUpdates()
            changeState(.resting)
            reconcileForeground()
            return true
        }
        restStartTime = nil
        isRestPaused = previous.pausedRest != nil
        restAccumulated = previous.pausedRest ?? 0
        startInstant = previous.paused ? nil : previous.date
        currentInterval = intervalNumber(at: getElapsedForUndo(previous, at: timestamp))
        emomEmittedSeconds.removeAll()
        changeState(previous.paused ? .paused : .running)
        if previous.paused {
            stopDisplayLink()
        } else {
            startDisplayLink()
            advance(to: timestamp)
        }
        return true
    }

    private func getElapsedForUndo(_ transition: ManualTransition, at timestamp: Date) -> TimeInterval {
        transition.elapsed + (transition.paused ? 0 : timestamp.timeIntervalSince(transition.date))
    }

    var canConfirmWorkout: Bool { pendingTransition?.canConfirm(at: now()) == true }

    func confirmWorkout() {
        let timestamp = now()
        guard pendingTransition?.canConfirm(at: timestamp) == true else { return }
        commitTransition()
    }

    private func resolveTransition(at timestamp: Date) {
        guard let pending = pendingTransition, timestamp >= pending.deadline else { return }
        commitTransition()
    }

    private func commitTransition() {
        guard let pending = pendingTransition else { return }
        pendingTransition = nil
        if pending.endsWorkout {
            if let rest = pending.pausedRest {
                recordRestTime(rest)
                isRestPaused = false
            } else {
                delegate?.timerDidFinishManualWork(set: pending.set, elapsed: pending.elapsed, at: calendarDate(for: pending.date))
                recordCompletedSet(workingTime: pending.elapsed, restTime: 0, endedEarly: pending.early ? true : nil)
            }
            accumulated = 0
            endWorkout(pending.early || completedSetDurations.contains { $0.endedEarly == true } ? .endedEarly : .completed)
        }
    }

    // MARK: - Public Accessors
    public var currentSetNumber: Int { currentSet }
    public var setDurations: [SetDuration] { completedSetDurations }

    // MARK: - Initialization
    public convenience init(configuration: TimerConfiguration) {
        self.init(configuration: configuration, restoredState: nil)
    }

    // Deterministic callers can drive both clocks from a single source.
    convenience init(configuration: TimerConfiguration, restoredState: WorkoutState?, now: @escaping () -> Date) {
        self.init(configuration: configuration, restoredState: restoredState, wallNow: now,
                  continuousSeconds: { now().timeIntervalSinceReferenceDate })
    }

    init(configuration: TimerConfiguration, restoredState: WorkoutState?,
         wallNow: @escaping () -> Date = Date.init,
         continuousSeconds: @escaping () -> TimeInterval = {
             // Darwin CLOCK_MONOTONIC includes time asleep, unlike CLOCK_UPTIME_RAW.
             Double(clock_gettime_nsec_np(CLOCK_MONOTONIC)) / 1_000_000_000
         }) {
        self.configuration = configuration
        self.wallNow = wallNow
        let origin = wallNow()
        let baseline = continuousSeconds()
        self.now = { origin.addingTimeInterval(continuousSeconds() - baseline) }
        guard let restoredState else { return }

        state = .paused
        accumulated = restoredState.elapsedSeconds
        currentSet = restoredState.currentSet
        completedSetDurations = restoredState.progress?.setDurations ?? []
        if let restElapsed = restoredState.progress?.restElapsed {
            restAccumulated = restElapsed
            isRestPaused = true
            accumulated = 0
        }
        currentInterval = intervalNumber(at: accumulated)
    }

    var restElapsedForRecovery: TimeInterval? {
        guard state == .resting || isRestPaused else { return nil }
        return getRestElapsed()
    }

    // MARK: - Cleanup
    deinit {
        // Ensure CADisplayLink is properly invalidated to prevent retain cycles
        stopDisplayLink()
    }

    // MARK: - Public Methods
    public func start() {
        start(at: now())
    }

    private func start(at timestamp: Date) {
        guard pendingTransition?.endsWorkout != true else { return }
        guard state == .idle || state == .paused || state == .resting else { return }

        if isRestPaused {
            isRestPaused = false
            restStartTime = timestamp
            changeState(.resting)
            startDisplayLink()
            delegate?.timerDidEmit(event: .resume)
            return
        }

        let wasResting = state == .resting

        if state == .idle {
            accumulated = 0
            currentInterval = 1
            currentSet = 1
            restAccumulated = 0
            completedSetDurations = []
            currentSetWorkingTime = 0
            countdownRemaining = countdownDuration

            // Start countdown instead of running
            startInstant = timestamp
            changeState(.countdown)
            startDisplayLink()
            delegate?.timerDidEmit(event: .countdownStart)
            return
        }

        // If coming from rest, we're starting a new set
        if wasResting {
            // Record the rest time for the previous set
            let actualRestTime = restAccumulated
            if let restStart = restStartTime {
                let finalRestTime = actualRestTime + timestamp.timeIntervalSince(restStart)
                recordRestTime(finalRestTime)
            }

            accumulated = 0
            currentInterval = 1
            currentSet += 1
            restAccumulated = 0
            emomEmittedSeconds.removeAll()
        }

        startInstant = timestamp
        changeState(.running)
        startDisplayLink()

        // Emit appropriate start event
        delegate?.timerDidEmit(event: wasResting ? .setStart : .resume)
    }

    public func pause() {
        if state == .running {
            if let startTime = startInstant {
                accumulated += now().timeIntervalSince(startTime)
            }
            changeState(.paused)
            stopDisplayLink()
            delegate?.timerDidEmit(event: .pause)
        } else if state == .resting {
            let timestamp = now()
            acceptSetTransition()
            handleRestTick(at: timestamp)
            guard state == .resting, let start = restStartTime else { return }
            restAccumulated += timestamp.timeIntervalSince(start)
            restStartTime = nil
            isRestPaused = true
            changeState(.paused)
            stopDisplayLink()
            delegate?.timerDidEmit(event: .pause)
        } else if state == .countdown {
            // Pause logic for countdown
            if let startTime = startInstant {
                let elapsed = now().timeIntervalSince(startTime)
                countdownRemaining = max(0, countdownDuration - elapsed)
            }
            changeState(.countdownPaused)
            stopDisplayLink()
        }
    }

    public func resume() {
        if state == .paused {
            start()
        } else if state == .countdownPaused {
            // Resume logic for countdown
            // Shift start time so that 'now - start' equals the elapsed time we had before pause
            let elapsedAlready = countdownDuration - countdownRemaining
            startInstant = now().addingTimeInterval(-elapsedAlready)
            
            changeState(.countdown)
            startDisplayLink()
        }
    }

    public func reset() {
        pendingTransition = nil
        stopDisplayLink()
        completion = nil
        changeState(.idle)
        startInstant = nil
        restStartTime = nil
        accumulated = 0
        restAccumulated = 0
        isRestPaused = false
        currentInterval = 1
        currentSet = 1
        completedSetDurations = []
        currentSetWorkingTime = 0
        countdownRemaining = countdownDuration

        // Reset all countdown/warning tracking sets
        emomEmittedSeconds.removeAll()
        restEmittedSeconds.removeAll()
        amrapEmittedWarnings.removeAll()
    }

    public func finish() {
        guard state != .finished, state != .idle else { return }
        if let restElapsed = restElapsedForRecovery {
            recordRestTime(restElapsed)
            isRestPaused = false
        } else if state == .running || state == .paused {
            let timestamp = now()
            if state == .running, let startTime = startInstant {
                accumulated += timestamp.timeIntervalSince(startTime)
            }
            delegate?.timerDidFinishManualWork(set: currentSet, elapsed: accumulated, at: calendarDate(for: timestamp))
        }

        endWorkout(.endedEarly)
    }

    public func completeSet() {
        guard state == .running else { return }
        completeSet(workingTime: getCurrentElapsed(), isManual: true, at: now())
    }

    private func completeSet(workingTime: TimeInterval, isManual: Bool, at timestamp: Date) {
        currentSetWorkingTime = workingTime
        accumulated = 0
        if isManual {
            delegate?.timerDidFinishManualWork(set: currentSet, elapsed: workingTime, at: calendarDate(for: timestamp))
            delegate?.timerDidEmit(event: .setComplete)
        }

        if shouldStartNextSet() {
            startRest(at: timestamp)
        } else {
            recordCompletedSet(workingTime: workingTime, restTime: 0)
            endWorkout(completedSetDurations.contains { $0.endedEarly == true } ? .endedEarly : .completed)
        }
    }

    private func endWorkout(_ outcome: Completion) {
        pendingTransition = nil
        completion = outcome
        stopDisplayLink()
        changeState(.finished)
        delegate?.timerDidEmit(event: .finish)
    }

    public func skipCountdown() {
        guard state == .countdown || state == .countdownPaused else { return }
        stopDisplayLink()
        startInstant = now()
        accumulated = 0
        changeState(.running)
        delegate?.timerDidEmit(event: .start)
        startDisplayLink()
    }

    public func skipRest() {
        acceptSetTransition()
        guard state == .resting else { return }
        stopDisplayLink()
        start()
    }

    public func getCurrentElapsed() -> TimeInterval {
        if completion == .completed {
            return completedSetDurations.last?.workingTime ?? 0
        }
        guard state == .running, let startTime = startInstant else {
            return accumulated
        }
        return accumulated + now().timeIntervalSince(startTime)
    }

    public func getRestElapsed() -> TimeInterval {
        guard state == .resting, let restStart = restStartTime else {
            return restAccumulated
        }
        return restAccumulated + now().timeIntervalSince(restStart)
    }

    /// Returns the total duration of the workout including all working time and rest periods
    public func getTotalDuration() -> TimeInterval {
        // Sum all completed set durations
        let completedTotal = completedSetDurations.reduce(0.0) { $0 + $1.totalTime }

        // A completed final set is already included in completedTotal.
        let currentWorking = completion == .completed ? 0 : getCurrentElapsed()

        // Add current rest time if we're resting
        let currentRest = restElapsedForRecovery ?? 0

        return completedTotal + currentWorking + currentRest
    }

    // MARK: - Private Multi-Set Methods
    private func startRest(at timestamp: Date) {
        guard let restDuration = configuration.restDurationSeconds, restDuration > 0 else {
            // No rest configured, record set with 0 rest and start next set immediately
            recordCompletedSet(workingTime: currentSetWorkingTime, restTime: 0)
            accumulated = 0
            currentInterval = 1
            currentSet += 1
            restAccumulated = 0
            emomEmittedSeconds.removeAll()
            startInstant = timestamp
            changeState(.running)
            delegate?.timerDidEmit(event: .setStart)
            startDisplayLink()
            return
        }

        // Record the working time for this set (rest time will be recorded when rest ends)
        recordCompletedSet(workingTime: currentSetWorkingTime, restTime: 0)

        stopDisplayLink()
        accumulated = 0
        restStartTime = timestamp
        restAccumulated = 0

        // Reset rest countdown tracking for this rest period
        restEmittedSeconds.removeAll()

        changeState(.resting)
        delegate?.timerDidEmit(event: .restStart)
        startDisplayLink()
    }

    private func shouldStartNextSet() -> Bool {
        return currentSet < configuration.numSets
    }

    /// Records the rest time for the most recently completed set
    private func recordRestTime(_ restTime: TimeInterval) {
        // Update the last recorded set with actual rest time
        if !completedSetDurations.isEmpty {
            let lastIndex = completedSetDurations.count - 1
            let lastSet = completedSetDurations[lastIndex]
            completedSetDurations[lastIndex] = SetDuration(
                setNumber: lastSet.setNumber,
                workingTime: lastSet.workingTime,
                restTime: restTime
            )
            completedSetDurations[lastIndex].endedEarly = lastSet.endedEarly
        }
    }

    /// Records a completed set with working and rest time
    private func recordCompletedSet(workingTime: TimeInterval, restTime: TimeInterval, endedEarly: Bool? = nil) {
        var duration = SetDuration(
            setNumber: currentSet,
            workingTime: workingTime,
            restTime: restTime
        )
        duration.endedEarly = endedEarly ?? (pendingTransition?.set == currentSet && pendingTransition?.early == true ? true : nil)
        completedSetDurations.append(duration)
    }

    // MARK: - Private Methods
    private func changeState(_ newState: TimerState) {
        state = newState
        delegate?.timerDidChangeState(newState)
    }

    private func startDisplayLink() {
        guard !displayUpdatesSuspended else { return }
        stopDisplayLink()
        displayLink = CADisplayLink(target: self, selector: #selector(tick))
        displayLink?.add(to: .main, forMode: .common)
    }

    private func stopDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
    }

    func suspendDisplayUpdates() {
        displayUpdatesSuspended = true
        stopDisplayLink()
    }

    @discardableResult
    func reconcileForeground() -> Bool {
        guard displayUpdatesSuspended else { return false }
        let timestamp = now()
        isReconcilingForeground = true
        // Consume expired phases at their deadlines so overshoot carries into the next phase.
        var previousState: TimerState
        var previousSet: Int
        repeat {
            previousState = state
            previousSet = currentSet
            advance(to: timestamp)
        } while state != previousState || currentSet != previousSet
        isReconcilingForeground = false
        displayUpdatesSuspended = false

        if state == .countdown || state == .running || state == .resting || pendingTransition != nil {
            startDisplayLink()
        }
        return true
    }

    @objc func tick() {
        guard !displayUpdatesSuspended else { return }
        advance(to: now())
    }

    private func advance(to timestamp: Date) {
        resolveTransition(at: timestamp)
        if state == .countdown {
            handleCountdownTick(at: timestamp)
        } else if state == .resting {
            handleRestTick(at: timestamp)
        } else if state == .running {
            handleRunningTick(at: timestamp)
        }
    }

    private func handleCountdownTick(at timestamp: Date) {
        guard let startTime = startInstant else { return }

        let elapsed = timestamp.timeIntervalSince(startTime)
        let remaining = max(0, countdownDuration - elapsed)

        // Emit beep events only at 3, 2, and 1
        // Use ceil() to align beeps with display (beep when crossing 3.0, 2.0, 1.0)
        let currentSecond = Int(ceil(remaining))
        let previousSecond = Int(ceil(countdownRemaining))
        if currentSecond != previousSecond {
            if currentSecond == 3 || currentSecond == 2 || currentSecond == 1 {
                delegate?.timerDidEmit(event: .countdown(currentSecond))
            }
        }

        countdownRemaining = remaining
        delegate?.timerDidTick(elapsed: elapsed, remaining: remaining)

        // When countdown finishes, transition to running
        if remaining <= 0 {
            startInstant = isReconcilingForeground ? startTime.addingTimeInterval(countdownDuration) : timestamp
            accumulated = 0
            changeState(.running)
            delegate?.timerDidEmit(event: .start)
        }
    }

    private func handleRunningTick(at timestamp: Date) {
        guard let startTime = startInstant else { return }

        let elapsed = accumulated + timestamp.timeIntervalSince(startTime)
        let remaining = calculateRemaining(elapsed: elapsed)

        // Check for set completion
        if let limit = configuration.totalDurationSeconds, elapsed >= Double(limit) {
            let deadline = startTime.addingTimeInterval(Double(limit) - accumulated)
            completeSet(workingTime: Double(limit), isManual: false,
                        at: isReconcilingForeground ? deadline : timestamp)
            return
        }

        // Check for interval transitions (EMOM)
        if configuration.timerType == .emom {
            checkIntervalTransition(elapsed: elapsed)
        }

        // Emit timing warnings for AMRAP
        if configuration.timerType == .amrap {
            checkAMRAPWarnings(remaining: remaining)
        }

        delegate?.timerDidTick(elapsed: elapsed, remaining: remaining)
    }

    private func handleRestTick(at timestamp: Date) {
        guard let restStart = restStartTime,
              let restDuration = configuration.restDurationSeconds else { return }

        let restElapsed = restAccumulated + timestamp.timeIntervalSince(restStart)
        let restRemaining = Double(restDuration) - restElapsed

        // Emit countdown sounds at 3, 2, 1 seconds before rest ends
        // Use ceil() to align beeps with display
        let currentSecond = Int(ceil(restRemaining))

        if (1...3).contains(currentSecond), restEmittedSeconds.insert(currentSecond).inserted {
            delegate?.timerDidEmit(event: .countdown(currentSecond))
        }

        // Check if rest period is complete
        if restRemaining <= 0 {
            let deadline = restStart.addingTimeInterval(Double(restDuration) - restAccumulated)
            start(at: isReconcilingForeground ? deadline : timestamp)
            return
        }

        // Notify delegate with rest countdown
        delegate?.timerDidTick(elapsed: restElapsed, remaining: restRemaining)
    }

    private func calculateRemaining(elapsed: TimeInterval) -> TimeInterval? {
        guard let total = configuration.totalDurationSeconds else { return nil }
        return Double(total) - elapsed
    }

    func intervalNumber(at elapsed: TimeInterval) -> Int {
        guard configuration.timerType == .emom,
              let intervalDuration = configuration.intervalDurationSeconds, intervalDuration > 0,
              let numIntervals = configuration.numIntervals, numIntervals > 0 else { return 1 }

        let intervalIndex = max(0, elapsed) / Double(intervalDuration)
        return Int(min(intervalIndex, Double(numIntervals - 1))) + 1
    }

    func intervalRemaining(at elapsed: TimeInterval) -> TimeInterval? {
        guard configuration.timerType == .emom,
              let intervalDuration = configuration.intervalDurationSeconds, intervalDuration > 0 else { return nil }

        let duration = Double(intervalDuration)
        return duration - max(0, elapsed).truncatingRemainder(dividingBy: duration)
    }

    private func checkIntervalTransition(elapsed: TimeInterval) {
        guard let timeUntilNextInterval = intervalRemaining(at: elapsed),
              let numIntervals = configuration.numIntervals else { return }

        let newInterval = intervalNumber(at: elapsed)
        if newInterval != currentInterval {
            currentInterval = newInterval
            emomEmittedSeconds.removeAll()
            delegate?.timerDidEmit(event: .intervalTick)
        }

        // The countdown targets the next boundary of the current interval.
        let currentSecond = Int(ceil(timeUntilNextInterval))
        if (1...3).contains(currentSecond), currentInterval < numIntervals,
           emomEmittedSeconds.insert(currentSecond).inserted {
            delegate?.timerDidEmit(event: .countdown(currentSecond))
        }
    }

    private var amrapEmittedWarnings: Set<String> = []

    private func checkAMRAPWarnings(remaining: TimeInterval?) {
        guard let remaining = remaining else { return }

        if remaining <= 60 && remaining > 59, amrapEmittedWarnings.insert("lastMinute").inserted {
            delegate?.timerDidEmit(event: .lastMinute)
        }

        if remaining <= 30 && remaining > 29, amrapEmittedWarnings.insert("thirtySeconds").inserted {
            delegate?.timerDidEmit(event: .thirtySecondsLeft)
        }

        if remaining <= 10 && remaining > 0, amrapEmittedWarnings.insert("tenSecCountdown").inserted {
            delegate?.timerDidEmit(event: .countdownTick(10))
        }
    }
}


