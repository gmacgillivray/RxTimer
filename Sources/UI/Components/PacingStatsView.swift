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
    let currentSet: Int
    let accentColor: Color
    let bottomInset: CGFloat
    let isExpanded: Bool
    let onToggle: () -> Void

    @Environment(\.horizontalSizeClass) private var widthClass
    @State private var selectedSet: Int?

    private var pad: Bool { widthClass == .regular }
    private var rowHeight: CGFloat { pad ? 30 : 24 }
    private var activeIndex: Int { max(0, currentSet - 1) }
    private var setIndex: Int { min(selectedSet ?? activeIndex, activeIndex) }
    private var activeRoundCount: Int {
        roundSplitSets.indices.contains(activeIndex) ? roundSplitSets[activeIndex].count : 0
    }

    private var rounds: [RoundSplitData] {
        roundSplitSets.indices.contains(setIndex) ? roundSplitSets[setIndex] : []
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Button(action: onToggle) {
                    Label("Splits", systemImage: isExpanded ? "chevron.down" : "list.bullet")
                        .font(.system(size: isExpanded && pad ? 21 : 16, weight: .bold))
                        // The material extends under the home indicator. Keep the full safe tap area.
                        .offset(y: isExpanded ? 0 : bottomInset / 2)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .tint(accentColor)
                .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
                if isExpanded {
                    Spacer(minLength: 2)
                    if currentSet > 1 { setPicker }
                }
            }
            .frame(height: pad && isExpanded ? 53 : 44)

            if isExpanded {
                if rounds.isEmpty {
                    Text("No rounds logged").font(.subheadline).foregroundStyle(.secondary)
                        .padding(.bottom, 8)
                } else {
                    splitTable(rounds)
                        .padding(.bottom, pad ? 10 : 8)
                }
            }
        }
        .padding(.horizontal, pad ? 26 : 12)
        .frame(maxWidth: .infinity)
        .background(isExpanded ? Color(white: 0.092) : Color.clear)
        .background(.regularMaterial)
        .onChange(of: currentSet) { _ in selectedSet = nil }
        .onChange(of: isExpanded) { _ in selectedSet = nil }
        .onChange(of: activeRoundCount) { _ in selectedSet = nil }
    }

    @ViewBuilder private var setPicker: some View {
        if currentSet > (pad ? 5 : 3) {
            Menu {
                ForEach(0..<currentSet, id: \.self) { i in
                    Button("Set \(i + 1)") { selectedSet = i }
                }
            } label: {
                Label("Set \(setIndex + 1)", systemImage: "chevron.down").frame(minHeight: 44)
            }
            .tint(accentColor)
        } else {
            HStack(spacing: 2) {
                ForEach(0..<currentSet, id: \.self) { i in
                    Button { selectedSet = i } label: {
                        Text("Set \(i + 1)")
                            .font(.system(size: pad ? 17 : 13, weight: .semibold))
                            .frame(width: pad ? 92 : 56, height: pad ? 32 : 26)
                            .foregroundColor(i == setIndex ? .black : .white.opacity(0.8))
                            .background(i == setIndex ? accentColor : .clear, in: RoundedRectangle(cornerRadius: 7))
                            .frame(height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(i == setIndex ? .isSelected : [])
                }
            }
            .padding(.horizontal, 3)
            .background {
                RoundedRectangle(cornerRadius: 10).fill(.white.opacity(0.09)).frame(height: pad ? 38 : 32)
            }
        }
    }

    private func splitTable(_ values: [RoundSplitData]) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(["Round", "Split", "vs prior", "Set time"], id: \.self) { title in
                    Text(title)
                        .font(.system(size: pad ? 17 : 13, weight: .semibold))
                        .foregroundColor(.white.opacity(title == "Split" ? 1 : 0.73))
                        .frame(height: rowHeight)
                }
            }
            .frame(width: pad ? 106 : 65, alignment: .leading)
            .accessibilityHidden(true)

            GeometryReader { geometry in
                let width = max(62, geometry.size.width / (pad ? 6 : 4))
                ScrollViewReader { scroll in
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 0) {
                            ForEach(values.indices, id: \.self) { i in
                                column(values, at: i)
                                    .frame(width: width)
                                    .background(i == values.count - 1 ? accentColor.opacity(0.14) : .clear,
                                                in: RoundedRectangle(cornerRadius: 11))
                                    .id(i)
                            }
                        }
                    }
                    .onAppear { scroll.scrollTo(values.count - 1, anchor: .trailing) }
                    .onChange(of: values.count) { n in scroll.scrollTo(n - 1, anchor: .trailing) }
                    .onChange(of: width) { _ in scroll.scrollTo(values.count - 1, anchor: .trailing) }
                }
                .id(setIndex)
            }
            .frame(height: 4 * rowHeight)
        }
    }

    private func column(_ values: [RoundSplitData], at i: Int) -> some View {
        let round = values[i]
        let delta = i == 0 ? nil : (round.splitTime - values[i - 1].splitTime).rounded(.towardZero)
        return VStack(spacing: 0) {
            Text("\(round.roundNumber)")
                .font(.system(size: pad ? 18 : 14, weight: .bold))
                .foregroundColor(i == values.count - 1 ? accentColor : .white.opacity(0.76))
                .frame(height: rowHeight)
            Text(TimeFormatter.format(round.splitTime))
                .font(.system(size: pad ? 25 : 18, weight: .bold, design: .rounded))
                .frame(height: rowHeight)
            Text(delta.map(TimeFormatter.compactSplitDelta) ?? "—")
                .font(.system(size: pad ? 18 : 14, weight: .semibold, design: .rounded))
                .foregroundColor(deltaColor(delta))
                .frame(height: rowHeight)
            Text(TimeFormatter.format(round.cumulativeTime))
                .font(.system(size: pad ? 18 : 14, weight: .medium, design: .rounded))
                .foregroundColor(.white.opacity(0.77))
                .frame(height: rowHeight)
        }
        .padding(.horizontal, 2)
        .lineLimit(1).minimumScaleFactor(0.55).monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Set \(setIndex + 1), round \(round.roundNumber). Split \(TimeFormatter.formatForVoiceOver(round.splitTime)). Delta \(delta.map(TimeFormatter.formatDeltaForVoiceOver) ?? "unavailable"). Set elapsed \(TimeFormatter.formatForVoiceOver(round.cumulativeTime))")
    }

    private func deltaColor(_ delta: TimeInterval?) -> Color {
        guard let delta, delta != 0 else { return .secondary }
        return delta < 0 ? Color(red: 0.32, green: 0.90, blue: 0.58) : Color(red: 1, green: 0.47, blue: 0.43)
    }
}
