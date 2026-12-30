import Foundation
import Combine

final class WorkoutStateManager {
    static let shared = WorkoutStateManager()

    private let userDefaults: UserDefaults
    private let persistence: PersistenceController
    private let stateKey = "com.workoutTimer.activeWorkoutState"
    private let expiryDuration: TimeInterval = 3600 // 1 hour

    init(userDefaults: UserDefaults = .standard, persistence: PersistenceController = .shared) {
        self.userDefaults = userDefaults
        self.persistence = persistence
    }

    // MARK: - Save State
    func saveState(_ state: WorkoutState) {
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(state)
            userDefaults.set(data, forKey: stateKey)
            userDefaults.synchronize()
        } catch {
            print("Failed to save workout state: \(error)")
        }
    }

    // MARK: - Load State
    func loadState() -> WorkoutState? {
        guard let data = userDefaults.data(forKey: stateKey) else {
            return nil
        }

        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let state = try decoder.decode(WorkoutState.self, from: data)

            // Don't restore countdown states - they're transient and meaningless after app restart
            if state.state == .countdown || state.state == .countdownPaused {
                clearState()
                return nil
            }

            // Check if state has expired (older than 1 hour)
            let age = Date().timeIntervalSince(state.lastUpdateTimestamp)
            if age >= expiryDuration && state.manualTransition == nil {
                if archiveExpiredWorkout(state) {
                    clearState()
                }
                return nil
            }

            return state
        } catch {
            print("Failed to load workout state: \(error)")
            // Clear corrupted state
            clearState()
            return nil
        }
    }

    private func archiveExpiredWorkout(_ state: WorkoutState) -> Bool {
        guard let progress = state.progress else {
            return persistence.saveWorkout(state, wasCompleted: false)
        }

        let engine = TimerEngine(configuration: state.configuration, restoredState: state)
        let rounds = RoundTracker(numSets: state.configuration.numSets, restoredState: state)
        if state.state != .resting && progress.restElapsed == nil {
            rounds.saveCurrentSetRounds(currentSet: state.currentSet)
        }
        var archived = state
        archived.elapsedSeconds = engine.getTotalDuration()
        return persistence.saveWorkout(archived, wasCompleted: false, roundSplits: rounds.allRoundSplits)
    }

    // MARK: - Clear State
    func clearState() {
        userDefaults.removeObject(forKey: stateKey)
        userDefaults.synchronize()
    }

}
