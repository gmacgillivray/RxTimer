import SwiftUI

/// Card component for displaying timer type with configuration preview
/// Adaptive sizing for iPhone and iPad layouts
struct TimerTypeCard: View {
    let timerType: TimerType
    let configuration: TimerConfiguration
    var hasQuickStart = false
    let onTap: () -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        Button(action: onTap) {
            if horizontalSizeClass == .compact {
                compactCard
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    cardHeader
                    Divider().background(Color.white.opacity(0.1))
                    configurationDetails
                }
                .background(cardBackground)
                .cornerRadius(16)
                .shadow(color: iconColor.opacity(0.2), radius: 8, x: 0, y: 4)
            }
        }
        .buttonStyle(CardButtonStyle())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(timerType.displayName) timer")
        .accessibilityHint("Double tap to configure timer with last used settings")
    }

    // MARK: - Header Section

    private var cardHeader: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: iconName)
                    .font(.system(size: 25, weight: .semibold))
                    .foregroundColor(iconColor)
                    .frame(width: 54, height: 54)
                    .background(iconColor.opacity(0.15), in: Circle())
                    .accessibilityHidden(true)
                Text(timerType.displayName.uppercased())
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .layoutPriority(1)
                    .accessibilityAddTraits(.isHeader)
            }
            Text(useCase)
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.white.opacity(0.72))
                .multilineTextAlignment(.leading)
                .frame(minHeight: 40, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
    }

    // Lighter accents keep the saved settings legible against the dark card.
    private var compactAccent: Color {
        switch timerType {
        case .forTime: return Color(red: 0.33, green: 0.69, blue: 1)
        case .amrap: return Color(red: 1, green: 0.62, blue: 0.22)
        case .emom: return Color(red: 0.71, green: 0.60, blue: 1)
        }
    }

    private var compactCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: iconName)
                    .font(.system(size: 24, weight: .semibold))
                    .frame(width: 50, height: 50)
                    .foregroundColor(compactAccent)
                    .background(compactAccent.opacity(0.15), in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(timerType.displayName.uppercased())
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text(compactDescription)
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.76))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .foregroundColor(.white.opacity(0.7))
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 12)
            .frame(minHeight: hasQuickStart ? 100 : 120)
            Divider()
            HStack(spacing: 12) {
                Text("Last used").font(.subheadline).foregroundColor(.white.opacity(0.7))
                Text(configurationSummary)
                    .font(.headline.monospacedDigit())
                    .foregroundColor(compactAccent)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 8)
            .frame(minHeight: hasQuickStart ? 58 : 66)
        }
        .multilineTextAlignment(.leading)
        .foregroundColor(.white)
        .padding(.horizontal, 18)
        .background(Color(white: 0.11), in: RoundedRectangle(cornerRadius: 20))
        .contentShape(Rectangle())
    }

    private var compactDescription: String {
        switch timerType {
        case .forTime: return "Finish as fast as possible"
        case .amrap: return "As many rounds as possible"
        case .emom: return "Start work every minute"
        }
    }

    // MARK: - Configuration Details

    private var configurationDetails: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("LAST USED")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundColor(.white.opacity(0.5))
                .tracking(0.5)

            Text(configurationSummary)
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundColor(.white)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .background(Color.white.opacity(0.03))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Last used configuration: \(configuration.workoutDetails(spoken: true))")
    }

    // MARK: - Background

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 16)
            .fill(
                LinearGradient(
                    colors: [
                        Color("CardBackground"),
                        Color("CardBackground").opacity(0.8)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                iconColor.opacity(0.3),
                                iconColor.opacity(0.1)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
    }

    // MARK: - Computed Properties

    private var iconName: String {
        switch timerType {
        case .forTime: return "stopwatch"
        case .amrap: return "flame.fill"
        case .emom: return "clock.arrow.circlepath"
        }
    }

    private var iconColor: Color {
        timerType.workoutAccent
    }

    /// User-focused description of when to use this timer
    private var useCase: String {
        switch timerType {
        case .forTime:
            return "Complete work as fast as possible"
        case .amrap:
            return "Maximum rounds in fixed time"
        case .emom:
            return "Work at the top of every minute"
        }
    }

    private var configurationSummary: String {
        configuration.workoutDetails()
    }
}

// MARK: - Button Styles

/// Button style for card tap (subtle scale effect)
struct CardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .opacity(configuration.isPressed ? 0.9 : 1.0)
            .animation(.easeInOut(duration: 0.1), value: configuration.isPressed)
    }
}

// MARK: - Preview

#if DEBUG
struct TimerTypeCard_Previews: PreviewProvider {
    static var previews: some View {
        ZStack {
            LinearGradient(
                colors: [Color("SecondaryBackground"), Color.black],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 20) {
                // AMRAP with configuration
                TimerTypeCard(
                    timerType: .amrap,
                    configuration: TimerConfiguration(
                        timerType: .amrap,
                        durationSeconds: 600
                    ),
                    onTap: { print("Card tapped") }
                )

                // For Time with cap
                TimerTypeCard(
                    timerType: .forTime,
                    configuration: TimerConfiguration(
                        timerType: .forTime,
                        timeCapSeconds: 1200
                    ),
                    onTap: { print("Card tapped") }
                )

                // EMOM
                TimerTypeCard(
                    timerType: .emom,
                    configuration: TimerConfiguration(
                        timerType: .emom,
                        numIntervals: 10,
                        intervalDurationSeconds: 60
                    ),
                    onTap: { print("Card tapped") }
                )
            }
            .padding()
        }
        .preferredColorScheme(.dark)
    }
}
#endif
