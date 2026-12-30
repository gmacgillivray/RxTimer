import SwiftUI

// ViewModel is defined elsewhere

/// Main timer selection screen with adaptive layout
/// iPhone: Vertical card stack
/// iPad: Grid layout with optional recent workouts
struct TimerSelectionView: View {
    @StateObject private var viewModel: TimerSelectionViewModel
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    // Internal navigation state
    @State private var showingConfiguration = false
    @State private var selectedConfiguration: TimerConfiguration?
    @Binding private var historyConfiguration: TimerConfiguration?
    @State private var showingSettings = false

    // Callbacks
    let onStartWorkout: (TimerConfiguration) -> Void
    let quickStartConfiguration: TimerConfiguration?
    let onQuickStart: (() -> Void)?

    init(
        onNavigateToHistory: @escaping () -> Void,
        onStartWorkout: @escaping (TimerConfiguration) -> Void,
        quickStartConfiguration: TimerConfiguration? = nil,
        onQuickStart: (() -> Void)? = nil,
        historyConfiguration: Binding<TimerConfiguration?> = .constant(nil)
    ) {
        self.onStartWorkout = onStartWorkout
        self.quickStartConfiguration = quickStartConfiguration
        self.onQuickStart = onQuickStart
        _historyConfiguration = historyConfiguration
        _viewModel = StateObject(
            wrappedValue: TimerSelectionViewModel(
                onSelectTimer: { _ in },
                onNavigateToHistory: onNavigateToHistory
            )
        )
    }

    var body: some View {
        NavigationView {
            ZStack {
                // Background gradient
                LinearGradient(
                    colors: [Color("SecondaryBackground"), Color.black],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()

                ScrollView {
                    contentLayout
                        .padding(isCompactWidth ? 20 : 36)
                }

                // Hidden NavigationLinks for programmatic navigation
                navigationLinks
            }
            .navigationTitle("RxTimer")
            .navigationBarTitleDisplayMode(isCompactWidth ? .inline : .large)
            .toolbar {
                // Keep the toolbar item unconditional for iOS 15's ToolbarContentBuilder.
                ToolbarItem(placement: .principal) {
                    if isCompactWidth {
                        Text("RxTimer").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                    }
                }
                ToolbarItem(placement: .navigationBarLeading) {
                    settingsButton
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    historyButton
                }
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
            }
        }
        .onChange(of: historyConfiguration) { configuration in
            guard let configuration else { return }
            selectedConfiguration = configuration
            showingConfiguration = true
            historyConfiguration = nil
        }
        .navigationViewStyle(.stack) // P0: Force single-column layout on all devices
        .preferredColorScheme(.dark)
    }

    // MARK: - Navigation Links

    private var navigationLinks: some View {
        ZStack {
            // Configuration navigation
            if let configuration = selectedConfiguration {
                NavigationLink(
                    destination: InlineConfigureTimerView(
                        configuration: configuration,
                        onStart: { config in
                            // Dismiss config view and start workout
                            showingConfiguration = false
                            selectedConfiguration = nil
                            viewModel.saveConfiguration(config)
                            onStartWorkout(config)
                        },
                        onCancel: {
                            showingConfiguration = false
                            selectedConfiguration = nil
                        }
                    ),
                    isActive: $showingConfiguration
                ) {
                    EmptyView()
                }
            }
        }
    }

    // MARK: - Layout

    @ViewBuilder
    private var contentLayout: some View {
        if isCompactWidth {
            iphoneLayout
        } else {
            ipadLayout
        }
    }

    // MARK: - iPhone Layout (Vertical Stack)

    private var iphoneLayout: some View {
        VStack(spacing: 18) {
            // Header text
            headerSection

            // Timer cards
            VStack(spacing: 16) {
                ForEach(TimerType.allCases, id: \.self) { timerType in
                    let configuration = viewModel.configuration(for: timerType)
                    TimerTypeCard(
                        timerType: timerType,
                        configuration: configuration,
                        hasQuickStart: hasQuickStart,
                        onTap: {
                            selectedConfiguration = configuration
                            showingConfiguration = true
                        }
                    )
                }
            }

            // Recent workout preview (if available)
            if let recent = viewModel.mostRecentWorkout {
                recentWorkoutCard(recent)
            }

            // Footer spacing
            Spacer()
                .frame(height: 40)
        }
        .padding(.top, 8)
    }

    // MARK: - iPad Layout (Grid)

    private var ipadLayout: some View {
        VStack(spacing: 32) {
            // Header text
            headerSection
                .padding(.horizontal, 8) // Align with grid

            // Timer cards in grid
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 305, maximum: 510), spacing: 18)],
                spacing: 24
            ) {
                ForEach(TimerType.allCases, id: \.self) { timerType in
                    let configuration = viewModel.configuration(for: timerType)
                    TimerTypeCard(
                        timerType: timerType,
                        configuration: configuration,
                        onTap: {
                            selectedConfiguration = configuration
                            showingConfiguration = true
                        }
                    )
                    .frame(maxHeight: 320)
                }
            }

            // Recent workouts section
            if let recent = viewModel.mostRecentWorkout {
                recentWorkoutsSection(recent)
            }

            Spacer()
                .frame(height: 40)
        }
        .padding(.top, 8)
    }

    // MARK: - Header Section

    private var hasQuickStart: Bool {
        quickStartConfiguration != nil && onQuickStart != nil
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: isCompactWidth ? 16 : 8) {
            Text("Select Timer")
                .font(.system(
                    size: isCompactWidth ? 32 : 44, // P2: Larger on iPad
                    weight: .bold,
                    design: .rounded
                ))
                .foregroundColor(.white)
                .accessibilityAddTraits(.isHeader)

            if let onQuickStart, let configuration = quickStartConfiguration {
                if isCompactWidth {
                    Button(action: onQuickStart) {
                        HStack(spacing: 13) {
                            Image(systemName: "play.fill")
                                .foregroundColor(.white)
                                .frame(width: 38, height: 38)
                                .background(Color.black, in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Start Last Workout").font(.headline)
                                Text("\(configuration.timerType.displayName) · \(configuration.workoutDetails())")
                                    .font(.subheadline)
                                    .foregroundColor(.black.opacity(0.7))
                            }
                        }
                        .multilineTextAlignment(.leading)
                        .foregroundColor(.black)
                        .padding(.horizontal, 17)
                        .padding(.vertical, 13)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(white: 0.95), in: RoundedRectangle(cornerRadius: 18))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("startLastWorkout")
                    .accessibilityLabel("Start last workout")
                    .accessibilityValue("\(configuration.timerType.displayName), \(configuration.workoutDetails(spoken: true))")
                } else {
                    Button(action: onQuickStart) {
                        Label("Start last workout", systemImage: "play.fill")
                            .font(.headline)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("startLastWorkout")
                    .accessibilityValue("\(configuration.timerType.displayName), \(configuration.workoutDetails(spoken: true))")

                    Text("\(configuration.timerType.displayName) · \(configuration.workoutDetails())")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityHidden(true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Settings Button

    private var settingsButton: some View {
        Button(action: { showingSettings = true }) {
            Image(systemName: "gearshape.fill")
                .font(.system(
                    size: isCompactWidth ? 18 : 22,
                    weight: .semibold
                ))
                .foregroundColor(.white)
                .frame(
                    width: isCompactWidth ? 44 : 52,
                    height: isCompactWidth ? 44 : 52
                )
        }
        .accessibilityLabel("Settings")
    }

    // MARK: - History Button

    private var historyButton: some View {
        Button(action: viewModel.navigateToHistory) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(
                    size: isCompactWidth ? 18 : 22, // P2: Larger icon on iPad
                    weight: .semibold
                ))
                .foregroundColor(.white)
                .frame(
                    width: isCompactWidth ? 44 : 52, // P2: Larger touch target on iPad
                    height: isCompactWidth ? 44 : 52
                )
        }
        .accessibilityLabel("Workout History")
        .accessibilityHint("View past workouts")
    }

    // MARK: - Recent Workout Card

    private func recentWorkoutCard(_ workout: WorkoutSummaryData) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            // Section header
            HStack {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.purple.opacity(0.8))

                Text("MOST RECENT")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundColor(.purple.opacity(0.8))
                    .tracking(0.5)

                Spacer()

                Button(action: viewModel.navigateToHistory) {
                    Text("View All")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundColor(.purple)
                }
                .accessibilityLabel("View all workout history")
            }

            Divider()
                .background(Color.white.opacity(0.1))

            // Workout summary
            HStack(spacing: 16) {
                // Timer type icon
                ZStack {
                    Circle()
                        .fill(timerColor(for: workout.configuration.timerType).opacity(0.15))
                        .frame(width: 44, height: 44)

                    Image(systemName: timerIcon(for: workout.configuration.timerType))
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(timerColor(for: workout.configuration.timerType))
                }

                // Details
                VStack(alignment: .leading, spacing: 4) {
                    Text(workout.configuration.timerType.displayName)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundColor(.white)

                    Text(formatWorkoutSummary(workout))
                        .font(.system(size: 14))
                        .foregroundColor(.white.opacity(0.6))
                }

                Spacer()

                // Timestamp
                Text(formatRelativeTime(workout.timestamp))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white.opacity(0.5))
            }
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.white.opacity(0.03))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(Color.purple.opacity(0.2), lineWidth: 1)
                )
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Most recent workout: \(workout.configuration.timerType.displayName), \(formatWorkoutSummary(workout)), \(formatRelativeTime(workout.timestamp))")
    }

    // MARK: - Recent Workouts Section (iPad)

    private func recentWorkoutsSection(_ workout: WorkoutSummaryData) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.purple.opacity(0.8))

                Text("RECENT WORKOUTS")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundColor(.purple.opacity(0.8))
                    .tracking(0.5)

                Spacer()

                Button(action: viewModel.navigateToHistory) {
                    HStack(spacing: 6) {
                        Text("View All")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))

                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundColor(.purple)
                }
                .accessibilityLabel("View all workout history")
            }

            recentWorkoutCard(workout)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Helpers

    private var isCompactWidth: Bool {
        horizontalSizeClass == .compact
    }

    private func timerIcon(for timerType: TimerType) -> String {
        switch timerType {
        case .forTime: return "stopwatch"
        case .amrap: return "flame.fill"
        case .emom: return "clock.arrow.circlepath"
        }
    }

    private func timerColor(for timerType: TimerType) -> Color {
        timerType.workoutAccent
    }

    private func formatWorkoutSummary(_ workout: WorkoutSummaryData) -> String {
        let totalSeconds = Int(workout.duration)
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60

        let durationString = seconds == 0 ? "\(minutes)m" : "\(minutes)m \(seconds)s"

        // Add set information if multi-set
        let setCount = workout.setDurations.count
        if setCount > 1 {
            return "\(durationString) • \(setCount) sets"
        }

        return durationString
    }

    private func formatRelativeTime(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

#if DEBUG
struct TimerSelectionView_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            // iPhone
            PreviewWrapper()
                .previewDevice("iPhone 15 Pro")
                .previewDisplayName("iPhone")

            // iPad
            PreviewWrapper()
                .previewDevice("iPad Pro 13-inch (M5)")
                .previewDisplayName("iPad")
        }
        .preferredColorScheme(.dark)
    }

    struct PreviewWrapper: View {
        var body: some View {
            TimerSelectionView(
                onNavigateToHistory: { },
                onStartWorkout: { _ in }
            )
        }
    }
}
#endif

// Accent colors for the home cards and active timers.
extension TimerType {
    var workoutAccent: Color {
        switch self {
        case .forTime: return Color("AccentColor")
        case .amrap: return .orange
        case .emom: return Color(red: 157.0 / 255, green: 101.0 / 255, blue: 224.0 / 255)
        }
    }
}
