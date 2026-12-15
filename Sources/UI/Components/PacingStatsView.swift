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

/// A reserved area below the workout controls. Recent splits appear first.
struct LiveSplitsPanel: View {
    let roundSplitSets: [[RoundSplitData]]
    let isLandscape: Bool
    let accentColor: Color
    let isExpanded: Bool
    let onToggle: () -> Void

    private var displayedSets: [(offset: Int, element: [RoundSplitData])] {
        roundSplitSets.enumerated().reversed().filter { !$0.element.isEmpty }
    }

    var body: some View {
        Group {
            if isLandscape {
                HStack(spacing: 8) {
                    toggle
                    if isExpanded {
                        splitList
                    } else {
                        Spacer(minLength: 0)
                    }
                }
            } else {
                VStack(spacing: 0) {
                    toggle
                    if isExpanded {
                        splitList
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .background(.regularMaterial)
    }

    private var toggle: some View {
        Button(action: onToggle) {
            Label("Splits", systemImage: isExpanded ? "chevron.down" : "list.bullet")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
        }
        .tint(accentColor)
        .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
    }

    @ViewBuilder
    private var splitList: some View {
        if displayedSets.isEmpty {
            Text("No rounds logged")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.bottom, isLandscape ? 0 : 8)
        } else if isLandscape {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 16) {
                    splitRows
                }
                .padding(.horizontal, 12)
            }
            .frame(height: 54)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    splitRows
                }
                .padding(.horizontal, 12)
            }
            .frame(height: 108)
        }
    }

    private var splitRows: some View {
        ForEach(displayedSets, id: \.offset) { set in
            ForEach(set.element.indices.reversed(), id: \.self) { index in
                let round = set.element[index]
                let previous = index > 0 ? set.element[index - 1] : nil
                splitRow(round, setNumber: set.offset + 1, previous: previous)
            }
        }
    }

    private func splitRow(_ round: RoundSplitData, setNumber: Int, previous: RoundSplitData?) -> some View {
        let delta = previous.map { (round.splitTime - $0.splitTime).rounded(.towardZero) }
        let title = roundSplitSets.count > 1 ? "Set \(setNumber) · Round \(round.roundNumber)" : "Round \(round.roundNumber)"
        let spoken = [
            title,
            "Split \(TimeFormatter.formatForVoiceOver(round.splitTime))",
            "Set elapsed \(TimeFormatter.formatForVoiceOver(round.cumulativeTime))",
            delta.map(TimeFormatter.formatDeltaForVoiceOver)
        ].compactMap { $0 }.joined(separator: ". ")

        return VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .fontWeight(.semibold)
            Text("Split \(TimeFormatter.format(round.splitTime)) · Set elapsed \(TimeFormatter.format(round.cumulativeTime))")
            if let delta {
                Text(TimeFormatter.formatDelta(delta))
            }
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(.primary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
}
