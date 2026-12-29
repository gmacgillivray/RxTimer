import SwiftUI

struct SettingsView: View {
    @ObservedObject private var settings = SettingsManager.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    private var phone: Bool { UIDevice.current.userInterfaceIdiom == .phone }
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
                    Text("Settings").font(phone ? .system(size: 30, weight: .bold) : .largeTitle.bold()).accessibilityAddTraits(.isHeader)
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
                if !phone { Divider() }
                GeometryReader { content in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            sectionTitle("Default clock view").padding(.top, phone ? 9 : tight ? 16 : 23)
                            if content.size.width < (phone ? 310 : 430) || typeSize.isAccessibilitySize {
                                VStack(spacing: 14) { clockChoices }
                            } else {
                                HStack(spacing: phone ? 10 : 14) { clockChoices }
                            }
                            Text(phone
                                 ? "Starts new and repeated workouts in this view. You can switch views during a workout."
                                 : "Applies to new workouts and repeats. Switching views during a workout only affects that session.")
                                .font(.subheadline)
                                .foregroundColor(secondary)
                                .lineSpacing(3)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.top, 12)
                            if phone { Color.clear.frame(height: 28) }
                            else { Spacer(minLength: tight ? 15 : 20) }
                            sectionTitle("Sound & haptics")
                            feedback(rowHeight: phone ? 62 : tight ? 61 : 71)
                        }
                        .frame(minHeight: content.size.height, alignment: phone ? .top : .center)
                    }
                }
            }
            .padding(phone ? 16 : inset)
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
                    Text(title)
                        .font(phone && !typeSize.isAccessibilitySize ? .system(size: 16, weight: .semibold) : .body.weight(.semibold))
                        .lineLimit(phone && !typeSize.isAccessibilitySize ? 1 : nil)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 4)
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundColor(selected ? accent : Color(white: 0.48))
                        .font(.system(size: phone ? 19 : 22))
                }
                VStack(spacing: 0) {
                    Text("03:24")
                        .font(.system(size: phone ? (performance ? 32 : 43) : performance ? 38 : 57, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    if performance {
                        HStack(spacing: 0) {
                            split(phone ? "CURRENT" : "THIS ROUND", time: "00:31")
                            Divider().frame(height: 26)
                            split(phone ? "LAST" : "LAST ROUND", time: "00:48")
                        }
                        .padding(.top, 3)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: phone ? 80 : 94)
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
            .padding(phone ? 12 : 16)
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
            Text(time).font(.system(size: phone ? 14 : 17, weight: .semibold))
        }
        .frame(maxWidth: .infinity)
    }
}
