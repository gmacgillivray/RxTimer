import SwiftUI

struct WorkoutDetailView: View {
    let workout: Workout
    let wide: Bool
    let onBack: () -> Void
    let onRepeat: (TimerConfiguration) -> Void

    var body: some View {
        let config = workout.repeatConfiguration
        let summary = workout.savedSummary
        if !wide, let summary {
            WorkoutSummaryView(data: summary, onDismiss: onBack, onRepeat: { onRepeat(summary.configuration) }, presentation: .history)
                .accessibilityAction(.escape, onBack)
        } else {
            VStack(spacing: 8) {
                if let summary {
                    WorkoutSummaryView(data: summary, onDismiss: onBack, presentation: .preview)
                } else {
                    WorkoutSummaryContentView(data: workout, showDate: true)
                }
                if let config {
                    Button { onRepeat(config) } label: {
                        Label("Repeat workout", systemImage: "arrow.counterclockwise")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .background(config.timerType.summaryAccent, in: RoundedRectangle(cornerRadius: 15))
                    }
                }
                if !wide { Button("Return to history", action: onBack).frame(minHeight: 44) }
            }
            .padding(.horizontal, 30)
            .padding(.vertical, 12)
        }
    }
}
