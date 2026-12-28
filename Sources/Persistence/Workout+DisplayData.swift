import Foundation
import CoreData

extension Workout: WorkoutSummaryDisplayData {
    // timerType and totalDurationSeconds already exist on Workout entity

    var date: Date? {
        self.timestamp
    }

    var roundSplitSets: [[WorkoutRoundSplit]] {
        guard let setsArray = sets?.array as? [WorkoutSet] else { return [] }

        return setsArray.map { workoutSet in
            guard let roundSplitsArray = workoutSet.roundSplits?.array as? [RoundSplit] else {
                return []
            }

            return roundSplitsArray
                .sorted { $0.roundNumber < $1.roundNumber }
                .map { split in
                    WorkoutRoundSplit(
                        id: split.id ?? UUID(),
                        roundNumber: Int(split.roundNumber),
                        splitTime: split.splitTime,
                        setElapsed: split.cumulativeTime >= split.splitTime ? split.cumulativeTime : nil
                    )
                }
        }
    }

    var setDurationDetails: [SetDuration] {
        guard let records = sets?.array as? [WorkoutSet] else { return [] }
        return records.compactMap { record in
            // Legacy records used the last split for work and never recorded actual rest.
            guard let rest = record.actualRestSeconds else { return nil }
            var duration = SetDuration(setNumber: Int(record.setNumber),
                                       workingTime: record.durationSeconds, restTime: rest.doubleValue)
            if !record.wasCompleted { duration.endedEarly = true }
            return duration
        }
    }
}

extension Workout {
    var repeatConfiguration: TimerConfiguration? {
        guard let saved = configuration, let mode = timerType.flatMap(TimerType.init(rawValue:)) else { return nil }
        let config = TimerConfiguration(
            timerType: mode,
            timeCapSeconds: saved.timeCapSeconds == 0 ? nil : Int(saved.timeCapSeconds),
            durationSeconds: saved.durationSeconds == 0 ? nil : Int(saved.durationSeconds),
            numIntervals: saved.numIntervals == 0 ? nil : Int(saved.numIntervals),
            intervalDurationSeconds: saved.intervalDurationSeconds == 0 ? nil : Int(saved.intervalDurationSeconds),
            numSets: Int(saved.numSets),
            restDurationSeconds: saved.numSets > 1 ? Int(saved.restDurationSeconds) : nil
        )
        return config.isUsable ? config : nil
    }

    // Older workouts store elapsed time but cannot separate actual work from rest.
    var savedSummary: WorkoutSummaryData? {
        guard let config = repeatConfiguration, let id, let timestamp else { return nil }
        let durations = setDurationDetails
        guard !durations.isEmpty else { return nil }
        let splits = roundSplitSets.map { set in
            set.map { RoundSplitDisplay(roundNumber: $0.roundNumber, splitTime: $0.splitTime, setElapsed: $0.setElapsed) }
        }
        return WorkoutSummaryData(id: id, configuration: config, duration: totalDurationSeconds,
                                  repCount: 0, roundCount: splits.last?.count ?? 0, wasCompleted: wasCompleted,
                                  roundSplits: splits, setDurations: durations, timestamp: timestamp)
    }
}
