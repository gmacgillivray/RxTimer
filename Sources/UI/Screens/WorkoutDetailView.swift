import SwiftUI
import CoreData

struct WorkoutDetailView: View {
    let workout: Workout
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            // Background gradient
            LinearGradient(
                colors: [Color("SecondaryBackground"), Color.black, Color.black],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                // Shared content (with date)
                WorkoutSummaryContentView(data: workout, showDate: true)

                // Done button
                Button(action: {
                    dismiss()
                }) {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle")
                            .font(.system(size: 18, weight: .semibold))
                        Text("Done")
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                    }
                    .frame(maxWidth: .infinity, minHeight: 60)
                    .background(
                        RoundedRectangle(cornerRadius: 16)
                            .fill(
                                LinearGradient(
                                    colors: [modeAccent.opacity(0.28), modeAccent.opacity(0.14)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .shadow(color: modeAccent.opacity(0.4), radius: 12, x: 0, y: 6)
                    )
                    .foregroundColor(.white)
                }
                .accessibilityLabel("Return to history")
                .padding()
            }
        }
        .navigationTitle("Workout Summary")
        .navigationBarTitleDisplayMode(.inline)
        .preferredColorScheme(.dark)
    }

    private var modeAccent: Color {
        workout.timerType.flatMap(TimerType.init(rawValue:))?.workoutAccent ?? .accentColor
    }
}
