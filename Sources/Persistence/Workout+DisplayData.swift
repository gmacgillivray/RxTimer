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
