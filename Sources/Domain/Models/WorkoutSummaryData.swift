import Foundation

// MARK: - Workout Summary Data
/// Contains all data needed to display workout summary
public struct WorkoutSummaryData: Equatable, Identifiable {
    public let id: UUID
    public let configuration: TimerConfiguration
    public let duration: TimeInterval
    public let repCount: Int
    public let roundCount: Int
    public let wasCompleted: Bool
    public let roundSplits: [[RoundSplitDisplay]]
    public let setDurations: [SetDuration]
    public let timestamp: Date

    public init(
        id: UUID = UUID(),
        configuration: TimerConfiguration,
        duration: TimeInterval,
        repCount: Int,
        roundCount: Int,
        wasCompleted: Bool,
        roundSplits: [[RoundSplitDisplay]],
        setDurations: [SetDuration] = [],
        timestamp: Date = Date()
    ) {
        self.id = id
        self.configuration = configuration
        self.duration = duration
        self.repCount = repCount
        self.roundCount = roundCount
        self.wasCompleted = wasCompleted
        self.roundSplits = roundSplits
        self.setDurations = setDurations
        self.timestamp = timestamp
    }
}

// MARK: - WorkoutSummaryDisplayData Conformance
extension WorkoutSummaryData: WorkoutSummaryDisplayData {
    public var timerType: String? {
        configuration.timerType.rawValue
    }

    public var totalDurationSeconds: Double {
        duration
    }

    public var date: Date? {
        timestamp
    }

    public var roundSplitSets: [[WorkoutRoundSplit]] {
        roundSplits.map { setRounds in
            setRounds.map { roundDisplay in
                WorkoutRoundSplit(
                    id: UUID(),
                    roundNumber: roundDisplay.roundNumber,
                    splitTime: roundDisplay.splitTime,
                    setElapsed: roundDisplay.setElapsed
                )
            }
        }
    }

    public var setDurationDetails: [SetDuration] {
        setDurations
    }
}

extension WorkoutSummaryData {
    // RoundTracker preallocates splits for planned sets, including unstarted ones.
    var recordedSets: [Int] {
        if !setDurations.isEmpty { return setDurations.map(\.setNumber) }
        return Array(1...max(1, (roundSplits.lastIndex { !$0.isEmpty } ?? 0) + 1))
    }

    var loggedRounds: Int { roundSplits.reduce(0) { $0 + $1.count } }

    func splits(in set: Int) -> [RoundSplitDisplay] {
        roundSplits.indices.contains(set - 1) ? roundSplits[set - 1] : []
    }

    func fullIntervals(in set: SetDuration) -> Int {
        guard let seconds = configuration.intervalDurationSeconds, seconds > 0,
              let limit = configuration.numIntervals else { return 0 }
        return min(limit, Int(set.workingTime / Double(seconds)))
    }

    var elapsedIntervals: Int {
        setDurations.reduce(0) { $0 + fullIntervals(in: $1) }
    }
}

struct SummarySplits {
    let rounds: [RoundSplitDisplay]

    var average: TimeInterval? {
        guard !rounds.isEmpty else { return nil }
        return rounds.reduce(0) { $0 + $1.splitTime } / Double(rounds.count)
    }

    func delta(at index: Int) -> TimeInterval? {
        guard index > 0, rounds.indices.contains(index) else { return nil }
        return rounds[index].splitTime - rounds[index - 1].splitTime
    }
}
