import SwiftUI

struct PacingStatsView: View {
    let currentRoundTimeText: String
    let lastRoundSplitTime: TimeInterval?
    let currentRoundVsLastDelta: TimeInterval?
    let accentColor: Color
    let currentRoundFontSize: CGFloat
    let lastRoundFontSize: CGFloat
    let deltaFontSize: CGFloat

    @Binding var areDetailsExpanded: Bool

    var body: some View {
        VStack(spacing: 8) {
            if areDetailsExpanded {
                HStack(spacing: 50) {
                    // Current Round Column
                    VStack(spacing: 6) {
                        Text("Current Round")
                            .font(.system(size: 14, weight: .medium, design: .rounded))
                            .foregroundColor(.secondary)
                            .textCase(.uppercase)

                        Text(currentRoundTimeText)
                            .font(.system(size: currentRoundFontSize, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(accentColor)
                    }

                    // Last Round Column
                    VStack(spacing: 6) {
                        Text("Last Round")
                            .font(.system(size: 14, weight: .medium, design: .rounded))
                            .foregroundColor(.secondary)
                            .textCase(.uppercase)

                        Text(lastRoundSplitTime.map(TimeFormatter.format) ?? "––:––")
                            .font(.system(size: lastRoundFontSize, weight: .medium, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(lastRoundSplitTime != nil ? .white.opacity(0.8) : .white.opacity(0.4))

                        // Delta indicator
                        if let delta = currentRoundVsLastDelta {
                            Text(TimeFormatter.formatDelta(delta))
                                .font(.system(size: deltaFontSize, weight: .medium))
                                .foregroundColor(delta > 0 ? .orange : .green)
                        } else {
                            Text(" ")
                                .font(.system(size: deltaFontSize, weight: .medium))
                                .accessibilityHidden(true)
                        }
                    }
                    .padding(.top, -6)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Pacing: Current Round \(currentRoundTimeText). Last Round \(lastRoundSplitTime.map(TimeFormatter.format) ?? "None"). \(currentRoundVsLastDelta.map { diff in diff > 0 ? "\(TimeFormatter.formatDeltaForVoiceOver(diff)) slower" : "\(TimeFormatter.formatDeltaForVoiceOver(diff)) faster" } ?? "")")
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            // Toggle Button
            Button(action: {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                    areDetailsExpanded.toggle()
                }
            }) {
                Image(systemName: areDetailsExpanded ? "chevron.compact.up" : "chevron.compact.down")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(.secondary.opacity(0.5))
                    .frame(width: 80, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(areDetailsExpanded ? "Collapse Pacing Details" : "Show Pacing Details")
        }
    }
}

/// Completed rounds in the reserved area below the workout controls.
struct LiveSplitsPanel: View {
    let roundSplitSets: [[RoundSplitData]]
    let accentColor: Color
    let isExpanded: Bool
    let onToggle: () -> Void

    private var displayedSets: [(offset: Int, element: [RoundSplitData])] {
        roundSplitSets.enumerated().reversed().filter { !$0.element.isEmpty }
    }

    var body: some View {
        VStack(spacing: 0) {
            Button(action: onToggle) {
                Label("Splits", systemImage: isExpanded ? "chevron.down" : "list.bullet")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
            }
            .tint(accentColor)
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")

            if isExpanded {
                if displayedSets.isEmpty {
                    Text("No rounds logged")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.bottom, 8)
                } else {
                    ScrollView {
                        VStack(spacing: 8) {
                            ForEach(displayedSets, id: \.offset) { set in
                                splitTable(set.element, setNumber: set.offset + 1)
                            }
                        }
                        .padding(.horizontal, 12)
                    }
                    .frame(height: 104)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .background(.regularMaterial)
    }

    private func splitTable(_ rounds: [RoundSplitData], setNumber: Int) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                cell(roundSplitSets.count > 1 ? "Set \(setNumber)" : "Round", header: true)
                cell("Split")
                cell("Delta")
                cell("Elapsed")
            }
            .frame(width: 66, alignment: .leading)
            .accessibilityHidden(true)

            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(rounds.indices, id: \.self) { index in
                        let round = rounds[index]
                        let delta = index > 0
                            ? (round.splitTime - rounds[index - 1].splitTime).rounded(.towardZero)
                            : nil
                        VStack(spacing: 0) {
                            cell("\(round.roundNumber)", header: true)
                            cell(TimeFormatter.format(round.splitTime))
                            cell(delta.map(TimeFormatter.formatDelta) ?? "—")
                            cell(TimeFormatter.format(round.cumulativeTime))
                        }
                        .frame(minWidth: 66)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Set \(setNumber), round \(round.roundNumber). Split \(TimeFormatter.formatForVoiceOver(round.splitTime)). Delta \(delta.map(TimeFormatter.formatDeltaForVoiceOver) ?? "unavailable"). Set elapsed \(TimeFormatter.formatForVoiceOver(round.cumulativeTime))")
                    }
                }
            }
        }
    }

    private func cell(_ text: String, header: Bool = false) -> some View {
        Text(text)
            .font(.caption.monospacedDigit().weight(header ? .semibold : .regular))
            .lineLimit(1)
            .padding(.horizontal, 4)
            .frame(height: 24)
    }
}
