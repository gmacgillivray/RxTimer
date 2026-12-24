import SwiftUI
import UIKit

struct TimerView: View {
    @StateObject private var viewModel: TimerViewModel

    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @Environment(\.verticalSizeClass) var verticalSizeClass
    @State private var confirmRestart = false
    @State private var areSplitsExpanded = false
    @State private var performance: Bool
    @State private var isWiderThanTall: Bool = false
    @State private var showUndoToast: Bool = false
    @State private var undoToastRoundNumber: Int = 0
    @State private var undoToastSplitTime: TimeInterval?
    @State private var undoToastDelta: TimeInterval?
    @State private var undoToastWorkItem: DispatchWorkItem?


    let onWorkoutStateChange: ((Bool) -> Void)?
    let onFinish: ((WorkoutSummaryData) -> Void)?

    init(
        configuration: TimerConfiguration,
        restoredState: WorkoutState? = nil,
        startedTimer: TimerViewModel? = nil,
        onWorkoutStarted: ((TimerConfiguration) -> Void)? = nil,
        onWorkoutStateChange: ((Bool) -> Void)? = nil,
        onFinish: ((WorkoutSummaryData) -> Void)? = nil
    ) {
        _performance = State(initialValue: SettingsManager.shared.usesPerformance(for: configuration.timerType))
        _viewModel = StateObject(wrappedValue: startedTimer ?? TimerViewModel(
            configuration: configuration,
            restoredState: restoredState,
            onWorkoutStarted: onWorkoutStarted
        ))
        self.onWorkoutStateChange = onWorkoutStateChange
        self.onFinish = onFinish
    }

    var body: some View {
        GeometryReader { geo in
        ZStack {
            // PERFORMANCE: Cache gradient backgrounds using .drawingGroup()
            // This flattens the two full-screen gradients into a single layer,
            // reducing GPU overhead from 60fps re-rendering
            ZStack {
                // Background gradient
                LinearGradient(
                    colors: [Color("SecondaryBackground"), Color.black, Color.black],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()

                // Accent glow effect based on timer type
                RadialGradient(
                    colors: [accentColorForTimerType.opacity(0.15), Color.clear],
                    center: .center,
                    startRadius: 50,
                    endRadius: 400
                )
                .ignoresSafeArea()
            }
            .drawingGroup() // Flatten gradient layers to optimize rendering

            // Show rest screen, countdown, or main timer
            if viewModel.state == .resting {
                VStack {
                    restPeriodView
                    finishRecovery
                    action("Skip Rest", perform: viewModel.skipRest)
                        .accessibilityLabel("Skip Rest and Start Next Set")
                }.padding()
            } else if viewModel.state == .countdown || viewModel.state == .countdownPaused {
                countdownView
            } else {
                mainTimerView
            }

        }
        .onAppear { isWiderThanTall = geo.size.width > geo.size.height }
        .onChange(of: geo.size) { newSize in
            isWiderThanTall = newSize.width > newSize.height
        }
        } // GeometryReader
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if viewModel.timerType != .emom && viewModel.manualTransition?.endsWorkout != true && (viewModel.state == .running || viewModel.state == .paused || viewModel.state == .resting) {
                LiveSplitsPanel(
                    roundSplitSets: areSplitsExpanded ? viewModel.liveRoundSplitSets : [],
                    accentColor: accentColorForTimerType,
                    isExpanded: areSplitsExpanded
                ) {
                    withAnimation {
                        areSplitsExpanded.toggle()
                    }
                }
            }
        }
        .alert("Restart workout?", isPresented: $confirmRestart) {
            Button("Cancel", role: .cancel) {}
            Button("Restart", role: .destructive) {
                areSplitsExpanded = false
                viewModel.resetTapped()
                viewModel.startTapped()
            }
        } message: { Text("This discards the current workout and all logged rounds.") }
        .navigationTitle(viewModel.timerTypeDisplayName)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(viewModel.state != .idle)
        .preferredColorScheme(.dark)
        .overlay(alignment: .topLeading) {
            if viewModel.state == .countdown || viewModel.state == .countdownPaused {
                Button("End early", action: viewModel.finishTapped).padding()
            }
        }
        .onChange(of: viewModel.currentSet) { _ in dismissUndoToast() }
        .onChange(of: viewModel.state) { newState in
            if newState != .running { dismissUndoToast() }
            let isActive = newState != .idle && newState != .finished
            onWorkoutStateChange?(isActive)

            // Prevent screen from sleeping during active workouts
            // Enable idle timer only when idle or finished to allow normal sleep behavior
            UIApplication.shared.isIdleTimerDisabled = (newState != .idle && newState != .finished)
        }
        .onChange(of: viewModel.result) { result in
            if let result {
                onFinish?(result)
            }
        }
        .onAppear {
            if let result = viewModel.result { onFinish?(result) }
            UIApplication.shared.isIdleTimerDisabled = viewModel.state != .idle && viewModel.state != .finished
        }
        .onDisappear {
            // Re-enable idle timer when view disappears to restore normal behavior
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    private func showRoundUndoToast(roundNumber: Int) {
        undoToastWorkItem?.cancel()
        undoToastRoundNumber = roundNumber
        undoToastSplitTime = viewModel.lastRoundSplitTime
        undoToastDelta = viewModel.latestCompletedRoundDelta?.rounded(.towardZero)
        withAnimation(.easeInOut(duration: 0.25)) {
            showUndoToast = true
        }
        let workItem = DispatchWorkItem { [self] in
            dismissUndoToast()
        }
        undoToastWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: workItem)
    }

    private func dismissUndoToast() {
        undoToastWorkItem?.cancel()
        undoToastWorkItem = nil
        withAnimation(.easeInOut(duration: 0.25)) {
            showUndoToast = false
        }
    }

    private func completedRoundDeltaColor(_ delta: TimeInterval) -> Color {
        if delta == 0 { return .secondary }
        return delta > 0 ? .red.opacity(0.9) : .green.opacity(0.9)
    }

    // MARK: - Undo Toast Content
    private var undoToastContent: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Round \(undoToastRoundNumber) completed")
                    .font(.system(size: horizontalSizeClass == .regular ? 24 : 18, weight: .bold, design: .rounded))
                    .foregroundColor(.white)

                HStack(spacing: 12) {
                    if let split = undoToastSplitTime {
                        Text(TimeFormatter.format(split))
                            .font(.system(size: horizontalSizeClass == .regular ? 20 : 16, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(.white.opacity(0.8))
                    }

                    if let delta = undoToastDelta {
                        Text(TimeFormatter.roundComparison(delta, round: undoToastRoundNumber))
                            .font(.system(size: horizontalSizeClass == .regular ? 18 : 14, weight: .medium, design: .rounded))
                            .foregroundColor(completedRoundDeltaColor(delta))
                    }
                }
            }
            Spacer()
            Button(action: {
                viewModel.undoLastRound()
                dismissUndoToast()
            }) {
                Text("Undo")
                    .font(.system(size: horizontalSizeClass == .regular ? 22 : 17, weight: .bold, design: .rounded))
                    .foregroundColor(accentColorForTimerType)
            }
        }
        .padding(.horizontal, horizontalSizeClass == .regular ? 24 : 20)
        .padding(.vertical, horizontalSizeClass == .regular ? 20 : 16)
        .background(
            RoundedRectangle(cornerRadius: horizontalSizeClass == .regular ? 16 : 14)
                .fill(Color("CardBackground"))
                .shadow(color: .black.opacity(0.4), radius: 8, x: 0, y: 4)
        )
        .frame(maxWidth: horizontalSizeClass == .regular ? 500 : .infinity)
        .padding(.horizontal, 20)
    }

    // MARK: - Countdown View
    private var countdownView: some View {
        VStack(spacing: isLandscape ? 12 : 28) {
            Spacer()

            Text(viewModel.state == .countdownPaused ? "Paused" : "Get Ready")
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .foregroundColor(.white)
                .textCase(.uppercase)

            ZStack {
                Text(viewModel.countdownText)
                    .font(.system(size: isLandscape ? (isIPadLandscape ? 140 : 72) : (horizontalSizeClass == .regular ? 200 : 100), weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(accentColorForTimerType)
                    .accessibilityLabel("Starting in \(viewModel.countdownText) seconds")
                    .opacity(viewModel.state == .countdownPaused ? 0.3 : 1.0)
                
                if viewModel.state == .countdownPaused {
                    Image(systemName: "play.fill")
                        .font(.system(size: 100))
                        .foregroundColor(.white.opacity(0.9))
                        .shadow(color: .black.opacity(0.4), radius: 10, x: 0, y: 4)
                }
            }

            Spacer()

            // Skip countdown hint
            if viewModel.state == .countdown {
                Button(action: {
                    viewModel.skipCountdown()
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 14, weight: .semibold))
                        Text("Tap to Skip")
                            .font(.system(size: 16, weight: .medium, design: .rounded))
                    }
                    .foregroundColor(.white.opacity(0.5))
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                }
                .accessibilityLabel("Skip countdown and start workout")
            }

            Spacer()
                .frame(height: 40)
        }
        .padding()
        .contentShape(Rectangle()) // Make full area tappable
        .onTapGesture {
            viewModel.toggleCountdownPause()
        }
    }

    // MARK: - Rest Period View
    private var restPeriodView: some View {
        VStack(spacing: horizontalSizeClass == .regular ? 12 : 24) {
            Spacer().frame(height: 44)

            // Rest heading
            VStack(spacing: 12) {
                Image(systemName: "pause.circle.fill")
                    .font(.system(size: 60))
                    .foregroundColor(accentColorForTimerType)

                Text("REST")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .textCase(.uppercase)

                Text("Between Sets")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(.secondary)
            }

            // Rest countdown
            if horizontalSizeClass == .regular {
                GeometryReader { geometry in
                    restClock(fontSize: clockFontSize(in: geometry.size))
                        .frame(width: geometry.size.width, height: geometry.size.height)
                }
            } else {
                restClock(fontSize: restTimerFontSize)
            }

            // Set indicator
            if viewModel.numSets > 1 {
                VStack(spacing: 8) {
                    Text("Completed Set \(viewModel.currentSet)")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.secondary)
                    Text("Next: Set \(viewModel.currentSet + 1) of \(viewModel.numSets)")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(.white)
                }
            }

            if horizontalSizeClass != .regular { Spacer() }
        }
        .padding()
    }

    private func restClock(fontSize: CGFloat) -> some View {
        Text(viewModel.restTimeText)
            .font(.system(size: fontSize, weight: .bold, design: .rounded))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.3)
            .foregroundColor(accentColorForTimerType)
            .accessibilityLabel("Rest Time Remaining: \(viewModel.restTimeText)")
    }

    // MARK: - Main Timer View
    private var mainTimerView: some View {
        VStack(spacing: 8) {
            workoutHeader
            GeometryReader { geometry in
                let size = geometry.size
                if isLandscape && performance {
                    HStack(spacing: 16) {
                        clockDisplay
                        metrics.frame(width: size.width * 0.34)
                    }
                } else {
                    VStack(spacing: 8) {
                        clockDisplay
                        if !isLandscape {
                            metrics.frame(height: size.height * (performance ? 0.38 : 0.13))
                        }
                    }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if viewModel.state == .running { viewModel.pauseTapped() }
            }
            workoutActions
        }
        .padding(.horizontal, horizontalSizeClass == .regular ? 32 : 12)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }

    private var logButton: some View {
        Button {
            viewModel.completeRound()
            showRoundUndoToast(roundNumber: viewModel.roundCount)
        } label: {
            Label("Log Round", systemImage: "plus")
                .font(.title3.bold()).frame(maxWidth: .infinity, minHeight: 60)
                .background(accentColorForTimerType, in: RoundedRectangle(cornerRadius: 16))
                .foregroundColor(.black)
        }
        .accessibilityLabel("Tap to complete round \(viewModel.roundCount + 1)")
    }

    private var workoutHeader: some View {
        HStack(spacing: 10) {
            Label(viewModel.timerTypeDisplayName.uppercased(), systemImage: "timer")
                .foregroundColor(accentColorForTimerType)
            Spacer()
            if viewModel.state == .running {
                Button("Tap to pause", action: viewModel.pauseTapped)
                    .font(.subheadline).foregroundColor(.secondary).frame(minHeight: 44)
                    .accessibilityLabel("Pause workout")
            }
            if isLandscape && !performance { counter }
            Spacer()
            if viewModel.numSets > 1 {
                Text("SET \(viewModel.currentSet) / \(viewModel.numSets)")
            }
            Button {
                performance.toggle()
                SettingsManager.shared.setPerformance(performance, for: viewModel.timerType)
            } label: {
                Image(systemName: performance ? "clock" : "chart.bar.fill")
                    .frame(width: 46, height: 46)
                    .background(.white.opacity(0.1), in: Circle())
            }
            .foregroundColor(accentColorForTimerType)
            .accessibilityLabel(performance ? "Switch to Clock" : "Switch to Performance")
        }
        .font(.headline).lineLimit(1).minimumScaleFactor(0.6)
    }

    private var counter: some View {
        let interval = viewModel.timerType == .emom
        return HStack(spacing: 8) {
            Text(interval ? "\(viewModel.currentInterval) / \(viewModel.numIntervals)" : "\(viewModel.roundCount)")
                .font(.system(size: isLandscape && !performance ? 26 : 38, weight: .bold))
                .foregroundColor(accentColorForTimerType)
            Text(interval ? "INTERVAL" : "ROUNDS LOGGED").font(.headline)
        }
        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.55)
    }

    private var clockReference: String {
        switch viewModel.timerType {
        case .forTime:
            return "Set elapsed · " + (viewModel.configuration.timeCapSeconds.map { TimeFormatter.format(Double($0)) + " cap" } ?? "No cap")
        case .amrap: return "Set remaining"
        case .emom: return "Interval remaining"
        }
    }

    private var clockDisplay: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let ring = !performance && !isLandscape && viewModel.progress != nil
            let diameter = min(size.width, size.height) * 0.95
            let digits = ring ? diameter * 0.29 : min(size.width * (performance ? 0.32 : 0.26), size.height * 0.64)
            ZStack {
                if ring, let fraction = viewModel.progress {
                    Circle().stroke(.white.opacity(0.13), lineWidth: diameter * 0.038)
                        .overlay(Circle().trim(from: 0, to: fraction)
                            .stroke(accentColorForTimerType, style: StrokeStyle(lineWidth: diameter * 0.038, lineCap: .round))
                            .rotationEffect(.degrees(-90)))
                        .frame(width: diameter, height: diameter)
                        .accessibilityHidden(true)
                }
                VStack(spacing: 4) {
                    Text(displayReference)
                        .font(.system(size: min(23, max(12, digits * 0.14)), weight: .semibold))
                        .foregroundColor(.secondary)
                    Text(displayTime)
                        .font(.system(size: digits, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(viewModel.state == .paused ? .yellow : .white)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel((viewModel.timerType == .forTime ? "Elapsed Time: " : displayReference + ": ") + displayTime)
                    if !ring, let fraction = viewModel.progress {
                        ProgressView(value: fraction).tint(accentColorForTimerType)
                            .accessibilityLabel(clockReference)
                            .accessibilityIdentifier("timerProgress")
                    }
                }
                .frame(width: ring ? diameter * 0.83 : size.width)
            }
            .lineLimit(1).minimumScaleFactor(0.35)
            .frame(width: size.width, height: size.height)
        }
    }

    private var metrics: some View {
        VStack(spacing: 8) {
            counter
            if performance {
                let emom = viewModel.timerType == .emom
                let left = Double(viewModel.configuration.totalDurationSeconds ?? 0) - viewModel.getCurrentElapsed()
                HStack(spacing: 0) {
                    metric(emom ? "SET ELAPSED" : "THIS ROUND", emom ? viewModel.emomElapsedTimeText : viewModel.currentRoundTimeText)
                    Divider()
                    metric(emom ? "SET LEFT" : "LAST ROUND", emom ? TimeFormatter.format(left) : viewModel.lastRoundSplitTime.map(TimeFormatter.format) ?? "—")
                }
                .padding(10)
                .frame(maxHeight: 130)
                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18))
                if !emom, let difference = viewModel.latestCompletedRoundDelta {
                    let delta = difference.rounded(.towardZero)
                    Text(TimeFormatter.roundComparison(delta, round: viewModel.roundCount))
                        .font(.headline).lineLimit(1).minimumScaleFactor(0.6)
                        .foregroundColor(completedRoundDeltaColor(delta))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(spacing: 4) {
            Text(title).font(.caption.bold()).foregroundColor(.secondary)
            Text(value).font(.system(size: 40, weight: .semibold)).monospacedDigit()
        }
        .lineLimit(1).minimumScaleFactor(0.4).frame(maxWidth: .infinity)
    }

    private func clockFontSize(in size: CGSize) -> CGFloat {
        max(1, min(size.width * 0.40, size.height * 0.85))
    }

    // MARK: - Secondary Info View
    private var isLandscape: Bool {
        verticalSizeClass == .compact || isIPadLandscape
    }

    /// True when iPad is in landscape orientation (wider than tall)
    private var isIPadLandscape: Bool {
        horizontalSizeClass == .regular && isWiderThanTall
    }

    private var accentColorForTimerType: Color {
        viewModel.timerType.workoutAccent
    }

    private var displayTime: String {
        if let transition = viewModel.manualTransition, transition.endsWorkout {
            return TimeFormatter.format(transition.elapsed)
        }
        return viewModel.timeText
    }

    private var displayReference: String {
        if viewModel.manualTransition?.endsWorkout == true { return "SET ELAPSED" }
        return (viewModel.state == .paused ? "PAUSED · " : "") + clockReference.uppercased()
    }

    private var restTimerFontSize: CGFloat {
        isLandscape ? 72 : 100
    }

    private var finishRecovery: some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { _ in
            if let transition = viewModel.manualTransition, viewModel.undoSeconds > 0 {
                HStack {
                    Text(transition.endsWorkout ? "Workout finished" : "Set finished")
                        .font(.headline)
                    Spacer()
                    Button {
                        viewModel.undoManualFinish()
                    } label: {
                        Label("Undo · \(viewModel.undoSeconds)s", systemImage: "arrow.uturn.backward")
                            .font(.headline).frame(minHeight: 44)
                    }
                    .accessibilityLabel("Undo finish")
                    .tint(accentColorForTimerType)
                }
                .padding(.horizontal, 18).padding(.vertical, 6)
                .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 16))
            }
        }
    }

    @ViewBuilder private var workoutActions: some View {
        if viewModel.manualTransition?.endsWorkout == true {
            finishRecovery
        } else if viewModel.state == .paused {
            if viewModel.roundCount > 0 && viewModel.timerType != .emom {
                Button("Undo Last Round", action: viewModel.undoLastRound)
                    .frame(minHeight: 44).tint(accentColorForTimerType)
            }
            HStack {
                action("Resume", color: accentColorForTimerType, ink: .black, perform: viewModel.resumeTapped)
                    .accessibilityLabel("Resume workout")
                action("End Workout", color: .red.opacity(0.22), ink: .red) {
                    viewModel.requestManualFinish(endEntireWorkout: true)
                }
                .accessibilityIdentifier("endWorkoutEarly")
                action("Restart") { confirmRestart = true }
            }
        } else if viewModel.state == .running {
            if viewModel.manualTransition != nil { finishRecovery }
            if showUndoToast { undoToastContent }
            HStack(spacing: 12) {
                if viewModel.timerType != .emom { logButton }
                action(viewModel.currentSet < viewModel.numSets ? "Finish Set" : "Finish Workout") {
                    dismissUndoToast()
                    viewModel.requestManualFinish()
                }
            }
        }
    }

    private func action(_ text: String, color: Color = .white.opacity(0.12),
                        ink: Color = .white, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Text(text).font(.title3.bold()).lineLimit(1).minimumScaleFactor(0.55)
                .frame(maxWidth: .infinity, minHeight: 60)
                .foregroundColor(ink)
                .background(color, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}
