import SwiftUI
import UIKit

struct TimerView: View {
    @StateObject private var viewModel: TimerViewModel

    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @Environment(\.verticalSizeClass) var verticalSizeClass
    @State private var areSplitsExpanded = false
    @State private var performance: Bool
    @State private var canvas = CGSize.zero
    @State private var roundConfirmationDeadline: Date?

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
        _performance = State(initialValue: SettingsManager.shared.usesPerformance(restoring: restoredState?.id))
        _viewModel = StateObject(wrappedValue: startedTimer ?? TimerViewModel(
            configuration: configuration,
            restoredState: restoredState,
            onWorkoutStarted: onWorkoutStarted
        ))
        self.onWorkoutStateChange = onWorkoutStateChange
        self.onFinish = onFinish
    }

    var body: some View {
        GeometryReader { viewport in
            timerContent(bottomInset: viewport.safeAreaInsets.bottom)
        }
    }

    private func timerContent(bottomInset: CGFloat) -> some View {
        GeometryReader { geo in
        ZStack {
            // PERFORMANCE: Cache gradient backgrounds using .drawingGroup()
            // This flattens the two full-screen gradients into a single layer,
            // reducing GPU overhead from 60fps re-rendering
            ZStack {
                // Background gradient
                LinearGradient(
                    colors: [Color(white: 0.07), Color(white: 0.045)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()

                // Accent glow effect based on timer type
                RadialGradient(
                    colors: [accentColorForTimerType.opacity(0.11), Color.clear],
                    center: .top,
                    startRadius: 0,
                    endRadius: max(400, geo.size.height * 0.65)
                )
                .ignoresSafeArea()
            }
            .drawingGroup() // Flatten gradient layers to optimize rendering

            if let sets = viewModel.pendingFinishSets {
                pendingFinishView(sets)
            } else if viewModel.state == .resting || viewModel.isRestPaused {
                restPeriodView
            } else if viewModel.state == .countdown || viewModel.state == .countdownPaused {
                countdownView
            } else {
                mainTimerView
            }

        }
        .onAppear { canvas = geo.size }
        .onChange(of: geo.size) { newSize in
            canvas = newSize
        }
        } // GeometryReader
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if viewModel.timerType != .emom && viewModel.manualTransition?.endsWorkout != true && (viewModel.state == .running || viewModel.state == .paused || viewModel.state == .resting) {
                LiveSplitsPanel(
                    roundSplitSets: areSplitsExpanded ? viewModel.liveRoundSplitSets : [],
                    currentSet: viewModel.currentSet,
                    accentColor: accentColorForTimerType,
                    bottomInset: bottomInset,
                    isExpanded: areSplitsExpanded
                ) {
                    withAnimation {
                        areSplitsExpanded.toggle()
                    }
                }
            }
        }
        .navigationTitle(viewModel.timerTypeDisplayName)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(viewModel.state != .idle)
        .preferredColorScheme(.dark)
        .overlay(alignment: .topLeading) {
            if viewModel.state == .countdown || viewModel.state == .countdownPaused {
                Button("End early", action: viewModel.finishTapped).padding()
            }
        }
        .task(id: roundConfirmationDeadline) {
            guard let deadline = roundConfirmationDeadline else { return }
            let delay = max(0, deadline.timeIntervalSince(viewModel.liveInstant))
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled, roundConfirmationDeadline == deadline else { return }
            roundConfirmationDeadline = nil
        }
        .onChange(of: viewModel.currentSet) { _ in roundConfirmationDeadline = nil }
        .onChange(of: viewModel.state) { newState in
            if newState != .running { roundConfirmationDeadline = nil }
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

    private func completedRoundDeltaColor(_ delta: TimeInterval) -> Color {
        if delta == 0 { return .secondary }
        return delta > 0 ? Color(red: 1, green: 0.47, blue: 0.43) : Color(red: 0.32, green: 0.90, blue: 0.58)
    }

    // Use the existing metric slot so feedback never changes the clock geometry.
    private var confirmingRound: Bool {
        roundConfirmationDeadline != nil && viewModel.state == .running && viewModel.lastRoundSplitTime != nil
    }

    @ViewBuilder private var roundConfirmation: some View {
        if confirmingRound, let split = viewModel.lastRoundSplitTime {
            let stacked = performance && isIPadLandscape && !areSplitsExpanded
            Group {
                if stacked {
                    VStack(spacing: 10 * timerScale) {
                        confirmationTitle
                        confirmationTime(split)
                        confirmationDelta
                        undoRoundButton(expanded: true)
                    }
                } else {
                    HStack(spacing: 8 * timerScale) {
                        VStack(alignment: .leading, spacing: 3 * timerScale) {
                            confirmationTitle
                            HStack(alignment: .firstTextBaseline, spacing: 10 * timerScale) {
                                confirmationTime(split)
                                confirmationDelta
                            }
                        }
                        Spacer(minLength: 0)
                        undoRoundButton(expanded: false)
                    }
                }
            }
            .lineLimit(1).minimumScaleFactor(0.65)
            .padding(.horizontal, 14 * timerScale)
            .padding(.vertical, 7 * timerScale)
            .background(Color(white: 0.145), in: RoundedRectangle(cornerRadius: 14 * timerScale))
            .frame(maxWidth: performance ? .infinity : 420 * timerScale)
            // Lift only the confirmation in tight layouts, leaving the clock and tap targets fixed.
            .offset(y: needsConfirmationSpace ? -8 : 0)
        }
    }

    private var needsConfirmationSpace: Bool {
        if areSplitsExpanded { return true }
        guard !performance else { return false }
        return isIPadLandscape || (horizontalSizeClass == .regular && viewModel.progress != nil)
    }

    private var confirmationTitle: some View {
        Label("ROUND \(viewModel.roundCount) LOGGED", systemImage: "checkmark")
            .font(.system(size: 15.5 * timerScale, weight: .semibold))
            .foregroundColor(.white.opacity(0.85))
    }

    private func confirmationTime(_ split: TimeInterval) -> some View {
        Text(TimeFormatter.format(split))
            .font(.system(size: 30 * timerScale, weight: .semibold, design: .rounded)).monospacedDigit()
            .accessibilityLabel(TimeFormatter.formatForVoiceOver(split))
    }

    @ViewBuilder private var confirmationDelta: some View {
        if let difference = viewModel.latestCompletedRoundDelta {
            let delta = difference.rounded(.towardZero)
            Text(delta == 0 ? "Same time" : "\(Int(abs(delta)))s " + (delta < 0 ? "faster" : "slower"))
                .font(.system(size: 16 * timerScale, weight: .semibold, design: .rounded)).monospacedDigit()
                .foregroundColor(completedRoundDeltaColor(delta))
                .accessibilityLabel(TimeFormatter.roundComparison(delta, round: viewModel.roundCount))
                .accessibilityIdentifier("confirmationDelta")
        }
    }

    private func undoRoundButton(expanded: Bool) -> some View {
        Button {
            guard let deadline = roundConfirmationDeadline, deadline > viewModel.liveInstant else { return }
            roundConfirmationDeadline = nil
            viewModel.undoLastRound()
        } label: {
            Text("Undo")
                .font(.system(size: 17 * timerScale, weight: .bold))
                .foregroundColor(accentColorForTimerType)
                .padding(.horizontal, 16 * timerScale)
                .frame(maxWidth: expanded ? .infinity : nil, minHeight: 46 * timerScale)
                .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 12 * timerScale))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Remove the last logged round")
    }

    // MARK: - Countdown View
    private var countdownView: some View {
        // Reserve the top and bottom controls first. Two digits must fit even at 10.
        let height = max(120, canvas.height - 128)
        let titleSize = max(24, min(canvas.width, height) * 0.115)
        let digitSize = max(72, min(canvas.width * 0.63, height * 0.59))
        return VStack(spacing: 0) {
            Spacer(minLength: 0)

            Text(viewModel.state == .countdownPaused ? "Paused" : "Get Ready")
                .font(.system(size: titleSize, weight: .semibold))
                .foregroundColor(.white)
                .textCase(.uppercase)

            ZStack {
                Text(viewModel.countdownText)
                    .font(.system(size: digitSize, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(accentColorForTimerType)
                    .accessibilityLabel("Starting in \(viewModel.countdownText) seconds")
                    .opacity(viewModel.state == .countdownPaused ? 0.3 : 1.0)

                if viewModel.state == .countdownPaused {
                    Image(systemName: "play.fill")
                        .font(.system(size: digitSize * 0.33))
                        .foregroundColor(.white.opacity(0.9))
                        .shadow(color: .black.opacity(0.4), radius: 10, x: 0, y: 4)
                }
            }

            Spacer(minLength: 0)

            // Skip countdown hint
            if viewModel.state == .countdown {
                Button(action: {
                    viewModel.skipCountdown()
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 14, weight: .semibold))
                        Text("Skip countdown")
                            .font(.system(size: 16, weight: .medium))
                    }
                    .foregroundColor(.white.opacity(0.78))
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                }
                .frame(minHeight: 44)
                .accessibilityLabel("Skip countdown and start workout")
            } else {
                Color.clear.frame(height: 44)
            }
        }
        .lineLimit(1).minimumScaleFactor(0.5)
        .padding(.horizontal, 16)
        .padding(.top, 52)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle()) // Make full area tappable
        .onTapGesture {
            viewModel.toggleCountdownPause()
        }
    }

    // MARK: - Rest Period View
    private var workoutTitle: some View {
        Label(viewModel.timerTypeDisplayName.uppercased(), systemImage: "timer")
            .foregroundColor(accentColorForTimerType)
            .overlay(alignment: .leading) {
                if viewModel.canEndEarly {
                    Button {
                        viewModel.requestManualFinish(endEntireWorkout: true)
                    } label: {
                        Text("End Early")
                            .font(.system(size: 14 * timerScale, weight: .medium))
                            .foregroundColor(.white.opacity(0.86))
                            .frame(minWidth: 72, minHeight: 44, alignment: .leading)
                            .fixedSize()
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Ends the entire workout with five seconds to undo.")
                    .offset(y: 26 * timerScale)
                }
            }
    }

    private var transitionHeader: some View {
        HStack {
            workoutTitle
            Spacer()
            Text("SET \(viewModel.currentSet) / \(viewModel.numSets)")
        }
        .font(.system(size: 17 * timerScale, weight: .bold))
        .lineLimit(1).minimumScaleFactor(0.65)
    }

    private func pendingFinishView(_ sets: [SetDuration]) -> some View {
        let total = sets.reduce(0) { $0 + $1.workingTime }
        let recent = sets.suffix(3).map { "S\($0.setNumber) " + TimeFormatter.format($0.workingTime) }
        return VStack(spacing: 8) {
            transitionHeader.zIndex(1)
            GeometryReader { proxy in
                let size = proxy.size
                let scale = min(timerScale, size.height / 210)
                VStack(spacing: min(size.height * 0.04, 14 * scale)) {
                    Text("WORKOUT FINISHED")
                        .font(.system(size: 16 * scale, weight: .semibold))
                        .tracking(1.4 * scale)
                        .foregroundColor(.white.opacity(0.78))
                        .accessibilityAddTraits(.isHeader)
                    Text(TimeFormatter.format(total))
                        .font(.system(size: min(size.width * 0.235, size.height * 0.46),
                                      weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .accessibilityLabel("Total work: " + TimeFormatter.formatForVoiceOver(total))
                    Text(viewModel.numSets == 1 ? "Total work" : "Total work · \(viewModel.currentSet) of \(viewModel.numSets) sets")
                        .font(.system(size: 24 * scale, weight: .bold))
                        .foregroundColor(accentColorForTimerType)
                    if sets.count > 1 {
                        Text(recent.joined(separator: "  ·  "))
                            .font(.system(size: 18 * scale, weight: .semibold))
                            .foregroundColor(.white.opacity(0.83)).monospacedDigit()
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.42)
                .frame(width: size.width, height: size.height)
            }
            // Refresh only the buttons while work time is frozen.
            TimelineView(.periodic(from: .now, by: 0.1)) { _ in
                VStack(spacing: 8 * timerScale) {
                    Text("Summary in \(viewModel.undoSeconds)s")
                        .font(.system(size: 16 * timerScale, weight: .semibold))
                        .monospacedDigit().foregroundColor(.white.opacity(0.8))
                    HStack(spacing: 12 * timerScale) {
                        finishChoice("Oops, I’m not done", icon: "arrow.uturn.backward", primary: true,
                                     action: viewModel.undoManualFinish)
                            .accessibilityHint("Return to the workout in its previous state")
                        finishChoice("I’m really done", icon: "checkmark", primary: false,
                                     action: viewModel.confirmWorkout)
                            .accessibilityHint("Save the workout and show the summary now")
                            .disabled(!viewModel.canConfirmWorkout)
                            .opacity(viewModel.canConfirmWorkout ? 1 : 0.55)
                    }
                }
            }
        }
        .padding(.horizontal, horizontalSizeClass == .regular ? 28 * timerScale : 12)
        .padding(.top, 14 * timerScale)
        .padding(.bottom, 24 * timerScale)
    }

    private func finishChoice(_ title: String, icon: String, primary: Bool,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2 * timerScale) {
                Image(systemName: icon)
                    .font(.system(size: 18 * timerScale, weight: .bold))
                Text(title)
                    .font(.system(size: 18 * timerScale, weight: .bold))
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: max(88, actionHeight))
            .foregroundColor(primary ? .black : .white)
            .background(Color(white: primary ? 0.95 : 0.17),
                        in: RoundedRectangle(cornerRadius: 15 * timerScale))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    private var restPeriodView: some View {
        VStack(spacing: 8) {
            transitionHeader.zIndex(1)
            GeometryReader { proxy in
                let size = proxy.size
                let scale = min(timerScale, size.height / 245)
                let digits = min(size.width * (isLandscape ? 0.25 : 0.33), size.height * 0.49)
                VStack(spacing: min(size.height * 0.035, 14 * scale)) {
                    Text(viewModel.isRestPaused ? "REST PAUSED" : "REST REMAINING")
                        .font(.system(size: 16 * scale, weight: .semibold))
                        .tracking(1.4 * scale)
                        .foregroundColor(.white.opacity(0.78))
                    Text(viewModel.restTimeText)
                        .font(.system(size: digits, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .overlay {
                            if viewModel.isRestPaused {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 25 * scale, weight: .bold))
                                    .padding(16 * scale)
                                    .background(.black.opacity(0.8), in: Circle())
                                    .overlay(Circle().strokeBorder(.white.opacity(0.45), lineWidth: 2))
                            }
                        }
                        .accessibilityLabel("Rest Time Remaining: \(viewModel.restTimeText)")
                    ProgressView(value: viewModel.restProgress)
                        .tint(accentColorForTimerType)
                        .scaleEffect(x: 1, y: 1.5 * scale)
                        .frame(width: size.width * 0.87)
                        .accessibilityLabel("Rest remaining")
                    Text("Up next · Set \(viewModel.currentSet + 1) of \(viewModel.numSets)")
                        .font(.system(size: 24 * scale, weight: .bold))
                        .foregroundColor(accentColorForTimerType)
                    if let previous = viewModel.getSetDurations().last {
                        let outcome = previous.endedEarly == true ? "ended early" : "complete"
                        Text("Set \(previous.setNumber) \(outcome) · \(TimeFormatter.format(previous.workingTime))")
                            .font(.system(size: 18 * scale, weight: .semibold))
                            .foregroundColor(.white.opacity(0.83)).monospacedDigit()
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.5)
                .frame(width: size.width, height: size.height)
                .overlay {
                    Button(action: viewModel.isRestPaused ? viewModel.resumeTapped : viewModel.pauseTapped) {
                        Color.clear.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(viewModel.isRestPaused ? "Resume rest" : "Pause rest")
                    .accessibilityValue(viewModel.restTimeText)
                }
            }

            if viewModel.isRestPaused {
                workoutActions
            } else {
                restActions
            }
        }
        .padding(.horizontal, horizontalSizeClass == .regular ? 28 * timerScale : 12)
        .padding(.top, 14 * timerScale)
        .padding(.bottom, viewModel.timerType == .emom ? 24 * timerScale : 8)
    }

    private var restActions: some View {
        HStack(spacing: 12 * timerScale) {
            if viewModel.manualTransition != nil {
                transitionUndo
            }
            action("Skip Rest", color: accentColorForTimerType, ink: .black, perform: viewModel.skipRest)
                .accessibilityLabel("Skip Rest and Start Next Set")
        }
    }

    private var finishUndoLabel: some View {
        let title = "Undo Finish Set · \(viewModel.undoSeconds)s"
        return Label(title, systemImage: "arrow.uturn.backward")
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.55)
            .accessibilityLabel("Undo Finish Set")
            .accessibilityValue("\(viewModel.undoSeconds) seconds remaining")
    }

    private var transitionUndo: some View {
        Button(action: viewModel.undoManualFinish) {
            finishUndoLabel
                .font(actionFont)
                .padding(.horizontal, 6 * timerScale)
                .frame(maxWidth: .infinity, minHeight: actionHeight)
                .foregroundColor(.black)
                .background(Color(white: 0.95))
                .overlay(alignment: .bottomLeading) {
                    GeometryReader { proxy in
                        accentColorForTimerType
                            .frame(width: proxy.size.width * CGFloat(viewModel.undoSeconds) / 5)
                    }
                    .frame(height: actionHeight * 0.08)
                }
                .clipShape(RoundedRectangle(cornerRadius: 15 * timerScale))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Main Timer View
    // Scale secondary content with the available workout area. An expanded split
    // table or a compact window needs room for both the clock and feedback.
    private var timerScale: CGFloat {
        guard horizontalSizeClass == .regular else { return 1 }
        let reference = isLandscape ? CGSize(width: 1180, height: 740) : CGSize(width: 820, height: 1100)
        let fit = min(canvas.width / reference.width, canvas.height / reference.height)
        return min(1.95, max(1, fit * 1.7))
    }

    private var actionHeight: CGFloat { 60 + (isLandscape ? 70 : 96) * (timerScale - 1) }
    private var actionFont: Font { .system(size: 20 * timerScale, weight: .bold) }
    private var minuteIntervals: Bool {
        viewModel.timerType == .emom && viewModel.configuration.intervalDurationSeconds == 60
    }

    private var mainTimerView: some View {
        VStack(spacing: 8) {
            workoutHeader.zIndex(1)
            GeometryReader { geometry in
                let size = geometry.size
                if isLandscape && performance {
                    HStack(spacing: 16) {
                        clockDisplay
                        metrics.frame(width: size.width * 0.37)
                    }
                } else {
                    VStack(spacing: 8) {
                        clockDisplay
                        if !isLandscape && (performance || viewModel.timerType == .emom) {
                            let fraction: CGFloat = viewModel.timerType == .emom ? (performance ? 0.48 : 0.17) : 0.36
                            metrics.frame(height: size.height * fraction)
                                .offset(y: viewModel.timerType == .emom || areSplitsExpanded ? 0 : -size.height * 0.065)
                        }
                    }
                }
            }
            // The pause surface sits behind the confirmation so Undo receives its own taps.
            .background {
                if viewModel.state == .running {
                    Button(action: viewModel.pauseTapped) {
                        Color.clear.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Pause workout")
                }
            }
            workoutActions
        }
        .padding(.horizontal, horizontalSizeClass == .regular ? 28 * timerScale : 12)
        .padding(.top, 8 * timerScale)
        .padding(.bottom, viewModel.timerType == .emom ? 24 * timerScale : 8)
    }

    private var logButton: some View {
        Button {
            viewModel.completeRound()
            roundConfirmationDeadline = viewModel.liveInstant.addingTimeInterval(5)
        } label: {
            HStack(spacing: 8 * timerScale) {
                Text("Log Round")
                Text(String(viewModel.roundCount))
                    .font(.system(size: 24 * timerScale, weight: .bold))
                    .monospacedDigit()
                    .padding(.horizontal, 6 * timerScale)
                    .frame(minWidth: 38 * timerScale, minHeight: 38 * timerScale)
                    .background(.white.opacity(0.32), in: RoundedRectangle(cornerRadius: 10 * timerScale))
            }
            .font(actionFont).lineLimit(1).minimumScaleFactor(0.6)
            .padding(.horizontal, 6 * timerScale)
            .frame(maxWidth: .infinity, minHeight: actionHeight)
            .background(accentColorForTimerType, in: RoundedRectangle(cornerRadius: 15 * timerScale))
            .foregroundColor(.black)
        }
        .accessibilityLabel("Tap to complete round \(viewModel.roundCount + 1)")
        .accessibilityValue(viewModel.roundCount == 1 ? "1 round logged" : "\(viewModel.roundCount) rounds logged")
    }

    // The engine also pauses during the five-second finish window. The finish choices replace the pause controls then.
    private var canResumeClock: Bool {
        viewModel.state == .paused && viewModel.manualTransition?.endsWorkout != true
    }

    private var workoutHeader: some View {
        let compact = canvas.width < 600
        let showCounter = viewModel.timerType == .emom && isLandscape && !performance
        let centerCounter = !compact && showCounter
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    workoutTitle
                    if canResumeClock {
                        Button("Tap to resume", action: viewModel.resumeTapped)
                            .font(.system(size: 13 * timerScale, weight: .medium)).foregroundColor(.white.opacity(0.8)).frame(minHeight: 44)
                    }
                }
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                // Equal flexible sides keep the middle independent of the details label.
                if centerCounter {
                    intervalCounter
                } else if viewModel.numSets > 1 {
                    setIndicator
                }
                HStack(spacing: 10) {
                    if centerCounter && viewModel.numSets > 1 {
                        setIndicator
                    }
                    Button {
                        performance.toggle()
                        SettingsManager.shared.setPerformance(performance, forWorkout: viewModel.workoutID)
                    } label: {
                        Text(performance ? "Hide details" : "Show details")
                            .font(.system(size: 15 * timerScale, weight: .semibold))
                            .padding(.horizontal, 10)
                            .frame(minHeight: max(44, 46 * timerScale))
                            .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .foregroundColor(accentColorForTimerType)
                    .accessibilityValue(performance ? "Performance view" : "Clock view")
                    .layoutPriority(1)
                }
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .trailing)
            }
            if compact && showCounter { intervalCounter }
        }
        .font(.system(size: 17 * timerScale, weight: .bold)).lineLimit(1).minimumScaleFactor(0.6)
    }

    private var setIndicator: some View {
        Text("SET \(viewModel.currentSet) / \(viewModel.numSets)")
    }

    private var intervalCounter: some View {
        HStack(spacing: 8) {
            Text("\(viewModel.currentInterval) / \(viewModel.numIntervals)")
                .font(.system(size: (isLandscape && !performance ? 26 : performance ? 48 : 38) * timerScale, weight: .bold))
                .foregroundColor(accentColorForTimerType)
            Text(minuteIntervals ? "MINUTE" : "INTERVAL")
                .font(.system(size: 15 * timerScale, weight: .semibold))
                .foregroundColor(.white.opacity(0.8))
        }
        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.55)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("intervalCounter")
    }

    private var clockReference: String {
        switch viewModel.timerType {
        case .forTime:
            return viewModel.configuration.timeCapSeconds.map { "Set elapsed · " + TimeFormatter.format(Double($0)) + " cap" } ?? ""
        case .amrap: return "Set remaining"
        case .emom: return minuteIntervals ? "Minute remaining" : "Interval remaining"
        }
    }

    private var clockDisplay: some View {
        let reserveSplit = !performance && viewModel.timerType != .emom
        // Keep the split close to the clock even when there is no ring.
        let faceLimit = canvas.width * (viewModel.progress == nil ? 0.42 : 0.92)
        // Move the reserved slot, so logging a round never shifts the clock.
        let raiseSplit = reserveSplit && !isLandscape && !areSplitsExpanded
        let lift: CGFloat = raiseSplit ? (viewModel.progress == nil ? canvas.height * 0.066 : 16 * timerScale) : 0
        // Use the open space below an uncapped landscape clock. With a progress
        // bar, reserve room for the entire stack so the confirmation clears the bar.
        let wideClock = reserveSplit && isIPadLandscape
        let landscapeLift: CGFloat = wideClock && viewModel.progress == nil ? 20 * timerScale : 0
        let clockLift = lift * (viewModel.progress == nil ? 0.5 : 0.45)
        return VStack(spacing: 8 * timerScale) {
            clockFace
                .offset(y: -clockLift)
                .frame(maxHeight: reserveSplit ? faceLimit : .infinity)
                .allowsHitTesting(canResumeClock)
            if reserveSplit {
                Color.clear
                    .frame(height: 76 * timerScale)
                    .allowsHitTesting(false)
                    .overlay {
                        if confirmingRound {
                            roundConfirmation
                        } else if let split = viewModel.lastRoundSplitTime {
                            metric("LAST ROUND", TimeFormatter.format(split))
                                .accessibilityElement(children: .combine)
                                .accessibilityIdentifier("lastRoundSplit")
                                .allowsHitTesting(false)
                        }
                    }
                    .offset(y: -lift - landscapeLift)
            }
        }
        .padding(.bottom, wideClock && viewModel.progress != nil ? 12 * timerScale : 0)
        .frame(maxHeight: .infinity)
    }

    private var clockFace: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let ring = !performance && !isLandscape && viewModel.progress != nil
            let diameter = min(size.width * 0.82, size.height * 0.94)
            let widthFactor: CGFloat = performance ? 0.355 : (isLandscape ? 0.298 : 0.338)
            let digits = ring ? diameter * 0.313 : min(size.width * widthFactor, size.height * 0.695)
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
                    if !displayReference.isEmpty {
                        Text(styledReference)
                            .font(.system(size: min(17 * timerScale, max(12, digits * 0.16)), weight: .semibold))
                            .foregroundColor(.white.opacity(0.78))
                    }
                    Text(viewModel.timeText)
                        .font(.system(size: digits, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(.white.opacity(canResumeClock ? 0.45 : 1))
                        .frame(maxWidth: .infinity)
                        .overlay {
                            if canResumeClock {
                                let side = max(44, digits * 0.58)
                                Image(systemName: "play.fill")
                                    .font(.system(size: side * 0.43, weight: .bold))
                                    .foregroundColor(.white)
                                    .offset(x: side * 0.035)
                                    .frame(width: side, height: side)
                                    .background(.black.opacity(0.68), in: Circle())
                                    .overlay(Circle().strokeBorder(.white.opacity(0.45), lineWidth: 2))
                                    .accessibilityHidden(true)
                            }
                        }
                        .accessibilityLabel((viewModel.timerType == .forTime ? "Elapsed Time: " : displayReference + ": ") + viewModel.timeText)
                    if !ring, let fraction = viewModel.progress {
                        ProgressView(value: fraction).tint(accentColorForTimerType)
                            .scaleEffect(x: 1, y: timerScale)
                            .accessibilityLabel(clockReference)
                            .accessibilityIdentifier("timerProgress")
                    }
                }
                .frame(width: ring ? diameter * 0.89 : size.width)
            }
            .lineLimit(1).minimumScaleFactor(0.35)
            .frame(width: size.width, height: size.height)
            .overlay {
                if canResumeClock {
                    Button(action: viewModel.resumeTapped) {
                        Color.clear.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Resume from clock")
                }
            }
        }
    }

    @ViewBuilder private var metrics: some View {
        if confirmingRound {
            roundConfirmation
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            workoutMetrics.allowsHitTesting(false)
        }
    }

    private var workoutMetrics: some View {
        VStack(spacing: 12 * timerScale) {
            if viewModel.timerType == .emom { intervalCounter }
            if performance {
                let emom = viewModel.timerType == .emom
                let left = Double(viewModel.configuration.totalDurationSeconds ?? 0) - viewModel.getCurrentElapsed()
                Group {
                    if isIPadLandscape && !areSplitsExpanded {
                        VStack(spacing: 12 * timerScale) { metricValues(emom: emom, left: left) }
                    } else {
                        HStack(spacing: 0) { metricValues(emom: emom, left: left) }
                    }
                }
                .padding(12 * timerScale)
                .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 14 * timerScale))
                if emom, let boundary = viewModel.nextIntervalBoundary {
                    Text((minuteIntervals ? "Next minute at " : "Next interval at ") + TimeFormatter.format(boundary))
                        .font(.system(size: 14 * timerScale, weight: .semibold))
                        .foregroundColor(.white.opacity(0.8)).lineLimit(1).minimumScaleFactor(0.55)
                } else if !emom, let difference = viewModel.latestCompletedRoundDelta {
                    let delta = difference.rounded(.towardZero)
                    Text(TimeFormatter.roundComparison(delta, round: viewModel.roundCount))
                        .font(.system(size: 14 * timerScale, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6)
                        .foregroundColor(completedRoundDeltaColor(delta))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private func metricValues(emom: Bool, left: TimeInterval) -> some View {
        metric(emom ? "SET ELAPSED" : "THIS ROUND",
               emom ? viewModel.emomElapsedTimeText : viewModel.currentRoundTimeText)
        if !isIPadLandscape || areSplitsExpanded { Divider().frame(maxHeight: 46 * timerScale) }
        metric(emom ? "SET LEFT" : "LAST ROUND",
               emom ? TimeFormatter.format(left) : viewModel.lastRoundSplitTime.map(TimeFormatter.format) ?? "—")
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(spacing: 4) {
            Text(title).font(.system(size: 13 * timerScale, weight: .bold)).foregroundColor(.white.opacity(0.78))
            Text(value).font(.system(size: 36 * timerScale, weight: .semibold, design: .rounded)).monospacedDigit()
        }
        .lineLimit(1).minimumScaleFactor(0.4).frame(maxWidth: .infinity)
    }

    private var isLandscape: Bool {
        verticalSizeClass == .compact || isIPadLandscape
    }

    /// True when iPad is in landscape orientation (wider than tall)
    private var isIPadLandscape: Bool {
        horizontalSizeClass == .regular && canvas.width > canvas.height
    }

    private var accentColorForTimerType: Color {
        // Lighter accents keep black button text legible on the active timer.
        switch viewModel.timerType {
        case .amrap: return Color(red: 1, green: 0.6, blue: 0.247)
        case .forTime: return Color(red: 0.365, green: 0.714, blue: 1)
        case .emom: return Color(red: 0.733, green: 0.604, blue: 1)
        }
    }

    private var displayReference: String {
        let reference = clockReference.uppercased()
        guard viewModel.state == .paused else { return reference }
        return reference.isEmpty ? "PAUSED" : "PAUSED · " + reference
    }

    private var styledReference: AttributedString {
        var label = AttributedString(displayReference)
        if viewModel.timerType == .forTime, let cap = viewModel.configuration.timeCapSeconds,
           let range = label.range(of: TimeFormatter.format(Double(cap)) + " CAP") {
            label[range].foregroundColor = accentColorForTimerType
        }
        return label
    }

    private var finishRecovery: some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { _ in
            if viewModel.manualTransition != nil, viewModel.undoSeconds > 0 {
                HStack {
                    Text("Set finished")
                        .font(.headline)
                    Spacer()
                    Button {
                        viewModel.undoManualFinish()
                    } label: {
                        finishUndoLabel
                            .font(.headline).frame(minHeight: 44)
                    }
                    .tint(accentColorForTimerType)
                }
                .padding(.horizontal, 18).padding(.vertical, 6)
                .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 15 * timerScale))
            }
        }
    }

    @ViewBuilder private var workoutActions: some View {
        if viewModel.state == .paused {
            Button(role: .destructive) {
                viewModel.requestManualFinish(endEntireWorkout: true)
            } label: {
                Text("End Workout")
                    .padding(.horizontal, 9 * timerScale)
                    .padding(.vertical, 5 * timerScale)
            }
            .accessibilityIdentifier("endWorkoutEarly")
            .font(.system(size: 20 * timerScale, weight: .semibold))
            .lineLimit(1).minimumScaleFactor(0.7)
            .buttonStyle(.bordered)
            .controlSize(.large)
        } else if viewModel.state == .running {
            if viewModel.manualTransition != nil { finishRecovery }
            HStack(spacing: 12 * timerScale) {
                if viewModel.timerType != .emom { logButton }
                action(viewModel.currentSet < viewModel.numSets ? "Finish Set" : "Finish Workout") {
                    roundConfirmationDeadline = nil
                    viewModel.requestManualFinish()
                }
            }
        }
    }

    private func action(_ text: String, color: Color = .white.opacity(0.12),
                        ink: Color = .white, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Text(text).font(actionFont).lineLimit(1).minimumScaleFactor(0.55)
                .frame(maxWidth: .infinity, minHeight: actionHeight)
                .foregroundColor(ink)
                .background(color, in: RoundedRectangle(cornerRadius: 15 * timerScale))
                .overlay(RoundedRectangle(cornerRadius: 15 * timerScale)
                    .strokeBorder(.white.opacity(0.22), lineWidth: 1.5 * timerScale))
        }
        .buttonStyle(.plain)
    }
}
