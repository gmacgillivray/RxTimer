import SwiftUI

struct SettingsView: View {
    @ObservedObject private var settings = SettingsManager.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    private let surface = Color(white: 0.105)
    private let secondary = Color(white: 0.69)
    private let accent = TimerType.forTime.summaryAccent
    private let teal = TimerType.emom.summaryAccent

    var body: some View {
        GeometryReader { geometry in
            let inset: CGFloat = geometry.size.width < 500 ? 18 : 26
            let tight = geometry.size.height < 690
            VStack(spacing: 0) {
                HStack {
                    Text("Settings").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 17, weight: .semibold))
                            .frame(width: 44, height: 44)
                            .background(Color(white: 0.15), in: Circle())
                    }
                    .accessibilityLabel("Close settings")
                }
                .padding(.bottom, tight ? 12 : 18)
                Divider()
                GeometryReader { content in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            sectionTitle("Default clock view").padding(.top, tight ? 16 : 23)
                            if content.size.width < 430 || typeSize.isAccessibilitySize {
                                VStack(spacing: 14) { clockChoices }
                            } else {
                                HStack(spacing: 14) { clockChoices }
                            }
                            Text("Applies to new workouts and repeats. Switching views during a workout only affects that session.")
                                .font(.subheadline)
                                .foregroundColor(secondary)
                                .lineSpacing(3)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.top, 12)
                            Spacer(minLength: tight ? 15 : 20)
                            sectionTitle("Sound & haptics")
                            feedback(rowHeight: tight ? 61 : 71)
                        }
                        .frame(minHeight: content.size.height)
                    }
                }
            }
            .padding(inset)
        }
        .frame(idealHeight: 700)
        .background(Color(white: 0.027).ignoresSafeArea())
        .foregroundColor(.white)
        .preferredColorScheme(.dark)
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.title3.weight(.semibold))
            .accessibilityAddTraits(.isHeader)
            .padding(.bottom, 14)
    }

    private func feedback(rowHeight: CGFloat) -> some View {
        VStack(spacing: 0) {
            setting("Sound effects", icon: "speaker.wave.2.fill", color: accent, value: $settings.audioEnabled)
                .frame(minHeight: rowHeight)
            Divider().padding(.leading, 54)
            setting("Countdown beeps", icon: "bell.fill", color: TimerType.amrap.summaryAccent,
                    value: $settings.countdownSoundsEnabled)
                .frame(minHeight: rowHeight)
                .disabled(!settings.audioEnabled)
                .opacity(settings.audioEnabled ? 1 : 0.5)
            Divider().padding(.leading, 54)
            setting("Haptic feedback", icon: "waveform", color: teal, value: $settings.hapticsEnabled)
                .frame(minHeight: rowHeight)
        }
        .padding(.horizontal, 18)
        .background(surface, in: RoundedRectangle(cornerRadius: 19))
    }

    private func setting(_ title: String, icon: String, color: Color, value: Binding<Bool>) -> some View {
        Toggle(isOn: value) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(color)
                    .frame(width: 39, height: 39)
                    .background(color.opacity(0.14), in: Circle())
                    .accessibilityHidden(true)
                Text(title).font(.body.weight(.medium))
            }
        }
        .tint(teal)
        .accessibilityLabel(title)
    }

    @ViewBuilder private var clockChoices: some View {
        clockChoice(performance: false)
        clockChoice(performance: true)
    }

    private func clockChoice(performance: Bool) -> some View {
        let selected = settings.defaultPerformance == performance
        let title = performance ? "Performance" : "Clock"
        return Button {
            settings.defaultPerformance = performance
        } label: {
            VStack(spacing: 11) {
                HStack {
                    Text(title).font(.body.weight(.semibold))
                    Spacer(minLength: 4)
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundColor(selected ? accent : Color(white: 0.48))
                        .font(.system(size: 22))
                }
                VStack(spacing: 0) {
                    Text("03:24")
                        .font(.system(size: performance ? 38 : 57, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    if performance {
                        HStack(spacing: 0) {
                            split("THIS ROUND", time: "00:31")
                            Divider().frame(height: 26)
                            split("LAST ROUND", time: "00:48")
                        }
                        .padding(.top, 3)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 94)
                .accessibilityHidden(true)
                // Both previews show 3:24 of a ten-minute workout.
                GeometryReader { track in
                    Capsule().fill(Color(white: 0.23))
                        .overlay(alignment: .leading) {
                            Capsule().fill(accent).frame(width: track.size.width * 0.34)
                        }
                }
                .frame(height: 4)
            }
            .padding(16)
            .background(selected ? accent.opacity(0.12) : surface, in: RoundedRectangle(cornerRadius: 18))
            .overlay {
                RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(selected ? accent : Color(white: 0.18), lineWidth: selected ? 2 : 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityHint(performance ? "Shows the timer with workout details." : "Shows a larger timer.")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func split(_ title: String, time: String) -> some View {
        VStack(spacing: 3) {
            Text(title).font(.system(size: 9, weight: .semibold)).foregroundColor(secondary)
            Text(time).font(.system(size: 17, weight: .semibold))
        }
        .frame(maxWidth: .infinity)
    }
}
