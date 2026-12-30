import CoreData
import Combine

final class PersistenceController: ObservableObject {
    @Published private(set) var storeUnavailable = false
    static let shared = PersistenceController()
    private static let model = NSManagedObjectModel.mergedModel(from: [Bundle.main])!

    let container: NSPersistentContainer
    private let pendingDirectory: URL
    private let historyWriter: NSManagedObjectContext
    private let beforeHistorySave: () throws -> Void
    private let pendingLock = NSLock()
    private var pendingInMemory: [UUID: PendingWorkout] = [:]

    private struct PendingWorkout: Codable {
        let state: WorkoutState
        let wasCompleted: Bool
        let roundSplits: [[RoundSplitData]]
        let finishedAt: Date
    }

    init(
        inMemory: Bool = false,
        storeURL: URL? = nil,
        pendingDirectory: URL? = nil,
        beforeHistorySave: @escaping () throws -> Void = {}
    ) {
        self.beforeHistorySave = beforeHistorySave
        let root = inMemory ? FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            : NSPersistentContainer.defaultDirectoryURL()
        self.pendingDirectory = pendingDirectory ?? root.appendingPathComponent("PendingWorkouts", isDirectory: true)

        container = NSPersistentContainer(name: "WorkoutTimer", managedObjectModel: Self.model)

        if inMemory {
            container.persistentStoreDescriptions.first!.type = NSInMemoryStoreType
        } else if let storeURL {
            container.persistentStoreDescriptions.first!.url = storeURL
        }

        historyWriter = container.newBackgroundContext()
        container.viewContext.automaticallyMergesChangesFromParent = true
        container.viewContext.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
        loadHistory()
    }

    func retryLoadingHistory() {
        guard storeUnavailable else { return }
        loadHistory()
    }

    private func loadHistory() {
        // A single synchronous store gates the app, including recovery and pending writes.
        // Always retry the same URL. Never reset a failed store or substitute an empty one.
        container.persistentStoreDescriptions.first?.shouldAddStoreAsynchronously = false
        container.loadPersistentStores { [weak self] _, error in
            self?.storeUnavailable = error != nil
            if let error {
                let failure = error as NSError
                NSLog("History unavailable (%@, %ld)", failure.domain, failure.code)
            }
        }
    }

    // MARK: - Finalized workouts

    /// Returns true once the result is durable in the pending queue or history.
    @discardableResult
    func saveWorkout(_ state: WorkoutState, wasCompleted: Bool, roundSplits: [[RoundSplitData]] = []) -> Bool {
        pendingLock.lock()
        defer { pendingLock.unlock() }
        let pending = pendingInMemory[state.id] ?? PendingWorkout(
            state: state, wasCompleted: wasCompleted, roundSplits: roundSplits, finishedAt: Date()
        )
        return retry(pending)
    }

    private func retry(_ pending: PendingWorkout) -> Bool {
        let durable = persistPending(pending)
        pendingInMemory[pending.state.id] = durable ? nil : pending
        return durable
    }

    private func persistPending(_ pending: PendingWorkout) -> Bool {
        let file = pendingFile(for: pending.state.id)
        if FileManager.default.fileExists(atPath: file.path) { return true }
        do {
            try FileManager.default.createDirectory(at: pendingDirectory, withIntermediateDirectories: true)
            try JSONEncoder().encode(pending).write(to: file, options: .atomic)
        } catch {
            // Keep the active snapshot if both durable stores are unavailable.
            return writeHistory(pending)
        }
        flush(pending, from: file)
        return true
    }

    func retryPendingWorkouts() {
        pendingLock.lock()
        defer { pendingLock.unlock() }
        let files = (try? FileManager.default.contentsOfDirectory(at: pendingDirectory, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension == "json" {
            do {
                let pending = try JSONDecoder().decode(PendingWorkout.self, from: Data(contentsOf: file))
                flush(pending, from: file)
            } catch {
                print("Could not read pending workout: \(error)")
            }
        }
        for pending in Array(pendingInMemory.values) {
            _ = retry(pending)
        }
    }

    func hasFinalizedWorkout(_ id: UUID) -> Bool {
        pendingLock.lock()
        defer { pendingLock.unlock() }
        if FileManager.default.fileExists(atPath: pendingFile(for: id).path) { return true }
        return historyWriter.performAndWait { (try? historyContains(id, in: historyWriter)) == true }
    }

    private func pendingFile(for id: UUID) -> URL {
        pendingDirectory.appendingPathComponent(id.uuidString).appendingPathExtension("json")
    }

    private func flush(_ pending: PendingWorkout, from file: URL) {
        guard writeHistory(pending) else { return }
        try? FileManager.default.removeItem(at: file)
    }

    private func historyContains(_ id: UUID, in context: NSManagedObjectContext) throws -> Bool {
        let request: NSFetchRequest<Workout> = Workout.fetchRequest()
        request.predicate = NSPredicate(format: "id == %@", id as NSUUID)
        request.fetchLimit = 1
        return try !context.fetch(request).isEmpty
    }

    private func writeHistory(_ pending: PendingWorkout) -> Bool {
        historyWriter.performAndWait {
            do {
                guard try !historyContains(pending.state.id, in: historyWriter) else { return true }
                insertWorkout(pending, in: historyWriter)
                try beforeHistorySave()
                try historyWriter.save()
                return true
            } catch {
                historyWriter.rollback()
                print("Workout history save deferred: \(error)")
                return false
            }
        }
    }

    private func insertWorkout(_ pending: PendingWorkout, in context: NSManagedObjectContext) {
        let workoutState = pending.state
        let wasCompleted = pending.wasCompleted
        let roundSplits = pending.roundSplits
        // Resolve entities on the active model even while migration has the previous model loaded.
        let workout = Workout(entity: Self.model.entitiesByName["Workout"]!, insertInto: context)
        workout.id = workoutState.id
        workout.timestamp = workoutState.startTimestamp
        workout.completedAt = wasCompleted ? pending.finishedAt : nil
        workout.timerType = workoutState.configuration.timerType.rawValue
        workout.totalDurationSeconds = workoutState.elapsedSeconds
        workout.wasCompleted = wasCompleted
        workout.notes = nil

        // Create configuration
        let config = WorkoutConfiguration(entity: Self.model.entitiesByName["WorkoutConfiguration"]!, insertInto: context)
        config.id = UUID()
        config.durationSeconds = Int32(workoutState.configuration.durationSeconds ?? 0)
        config.timeCapSeconds = Int32(workoutState.configuration.timeCapSeconds ?? 0)
        config.numIntervals = Int32(workoutState.configuration.numIntervals ?? 0)
        config.intervalDurationSeconds = Int32(workoutState.configuration.intervalDurationSeconds ?? 0)
        config.numSets = Int32(workoutState.configuration.numSets)
        config.restDurationSeconds = Int32(workoutState.configuration.restDurationSeconds ?? 0)
        
        workout.configuration = config

        // Create WorkoutSet entities with round splits
        for (setIndex, setRounds) in roundSplits.enumerated() {
            let workoutSet = WorkoutSet(entity: Self.model.entitiesByName["WorkoutSet"]!, insertInto: context)
            workoutSet.id = UUID()
            workoutSet.setNumber = Int32(setIndex + 1)
            workoutSet.startedAt = workoutState.startTimestamp // Approximate
            let recorded = workoutState.progress?.setDurations.first { $0.setNumber == setIndex + 1 }
            let completed = recorded.map { $0.endedEarly != true } ?? wasCompleted
            workoutSet.completedAt = completed ? pending.finishedAt : nil
            workoutSet.wasCompleted = completed

            if let recorded {
                workoutSet.durationSeconds = recorded.workingTime
                workoutSet.actualRestSeconds = NSNumber(value: recorded.restTime)
            } else if let lastRound = setRounds.last {
                workoutSet.durationSeconds = lastRound.cumulativeTime
            } else {
                workoutSet.durationSeconds = 0
            }

            workoutSet.workout = workout

            // Create RoundSplit entities for this set
            for roundInfo in setRounds {
                let roundSplit = RoundSplit(entity: Self.model.entitiesByName["RoundSplit"]!, insertInto: context)
                roundSplit.id = UUID()
                roundSplit.roundNumber = Int16(roundInfo.roundNumber)
                roundSplit.splitTime = roundInfo.splitTime
                roundSplit.cumulativeTime = roundInfo.cumulativeTime
                roundSplit.timestamp = roundInfo.timestamp
                roundSplit.workoutSet = workoutSet
            }
        }

    }

    // MARK: - Fetch Workouts
    func fetchAllWorkouts() -> [Workout] {
        let fetchRequest: NSFetchRequest<Workout> = Workout.fetchRequest()
        fetchRequest.sortDescriptors = [NSSortDescriptor(key: "timestamp", ascending: false)]

        do {
            return try container.viewContext.fetch(fetchRequest)
        } catch {
            print("Failed to fetch workouts: \(error)")
            return []
        }
    }

    // MARK: - Delete Workout
    func deleteWorkout(_ workout: Workout) {
        let context = container.viewContext
        context.delete(workout)

        do {
            try context.save()
        } catch {
            print("Failed to delete workout: \(error)")
        }
    }
}
