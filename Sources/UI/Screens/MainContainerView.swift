import SwiftUI

struct MainContainerView: View {
    // MARK: - State Management (Single source of truth)
    @State private var navState: AppNavigationState = .home
    @StateObject private var lastWorkout = LastWorkoutStore()

    // Transient data carried between navigation states
    @State private var pendingWorkoutSummary: WorkoutSummaryData?

    @State private var historyConfiguration: TimerConfiguration?

    // State restoration prompt
    @State private var pendingRestoredState: WorkoutState?
    @State private var showRestorePrompt: Bool = false

    var body: some View {
        TimerSelectionView(
            onNavigateToHistory: {
                navState = .history
            },
            onWorkoutComplete: { summary in
                pendingWorkoutSummary = summary
            },
            onStartWorkout: startWorkout,
            quickStartConfiguration: lastWorkout.configuration,
            onQuickStart: startLastWorkout,
            historyConfiguration: $historyConfiguration
        )
        // Active workout full-screen cover
        .fullScreenCover(isPresented: Binding(
            get: {
                if case .activeWorkout = navState { return true }
                return false
            },
            set: { if !$0 { navState = .home } }
        )) {
            if case .activeWorkout(let config, let restoredState, let startedTimer) = navState {
                WorkoutSessionView(
                    configuration: config,
                    restoredState: restoredState,
                    startedTimer: startedTimer,
                    onWorkoutStarted: lastWorkout.recordStartedWorkout,
                    onDone: { navState = .home },
                    onRepeat: startWorkout
                )
                .id(startedTimer.map(ObjectIdentifier.init))
            }
        }
        // Workout completion summary (from config views)
        .fullScreenCover(item: $pendingWorkoutSummary) { summary in
            WorkoutSummaryView(
                data: summary,
                onDismiss: {
                    pendingWorkoutSummary = nil
                },
                onRepeat: {
                    pendingWorkoutSummary = nil
                    startWorkout(summary.configuration)
                }
            )
        }
        // History full screen
        .fullScreenCover(isPresented: Binding(
            get: { navState == .history },
            set: { if !$0 { navState = .home } }
        )) {
            WorkoutHistoryView { configuration in
                historyConfiguration = configuration
                navState = .home
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            checkForStateRestoration()
        }
        .alert("Resume Workout?", isPresented: $showRestorePrompt) {
            Button("Resume") {
                if let state = pendingRestoredState {
                    navState = .activeWorkout(state.configuration, restoredState: state)
                }
                pendingRestoredState = nil
            }
            Button("Discard", role: .destructive) {
                WorkoutStateManager.shared.clearState()
                pendingRestoredState = nil
            }
        } message: {
            if let state = pendingRestoredState {
                Text("You have an unfinished \(state.configuration.timerType.displayName) workout. Would you like to resume where you left off?")
            }
        }
    }

    private func startWorkout(_ configuration: TimerConfiguration) {
        let timer = lastWorkout.startWorkout(configuration)
        navState = .activeWorkout(configuration, restoredState: nil, startedTimer: timer)
    }

    private func startLastWorkout() {
        guard navState == .home, !showRestorePrompt, let timer = lastWorkout.startLastWorkout() else { return }
        navState = .activeWorkout(timer.configuration, restoredState: nil, startedTimer: timer)
    }

    private func checkForStateRestoration() {
        if let savedState = WorkoutStateManager.shared.loadState() {
            if PersistenceController.shared.hasFinalizedWorkout(savedState.id) {
                WorkoutStateManager.shared.clearState()
                return
            }
            if savedState.manualTransition != nil {
                navState = .activeWorkout(savedState.configuration, restoredState: savedState)
                return
            }
            pendingRestoredState = savedState
            showRestorePrompt = true
        }
    }
}

/// Keeps the workout and its result in a single presentation. The summary
/// stays visible while the cover dismisses. Repeat replaces the whole session.
private struct WorkoutSessionView: View {
    let configuration: TimerConfiguration
    let restoredState: WorkoutState?
    let startedTimer: TimerViewModel?
    let onWorkoutStarted: (TimerConfiguration) -> Void
    let onDone: () -> Void
    let onRepeat: (TimerConfiguration) -> Void

    @State private var summary: WorkoutSummaryData?

    var body: some View {
        if let summary {
            WorkoutSummaryView(
                data: summary,
                onDismiss: onDone,
                onRepeat: { onRepeat(summary.configuration) }
            )
        } else {
            TimerView(
                configuration: configuration,
                restoredState: restoredState,
                startedTimer: startedTimer,
                onWorkoutStarted: onWorkoutStarted,
                onFinish: { summary = $0 }
            )
        }
    }
}
