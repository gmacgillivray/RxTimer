import SwiftUI

public struct RoundSplitDisplay: Equatable {
    public let roundNumber: Int
    public let splitTime: TimeInterval
    public let setElapsed: TimeInterval?
    
    public init(roundNumber: Int, splitTime: TimeInterval, setElapsed: TimeInterval? = nil) {
        self.roundNumber = roundNumber
        self.splitTime = splitTime
        self.setElapsed = setElapsed
    }
}

struct WorkoutSummaryView: View {
    let data: WorkoutSummaryData
    let onDismiss: () -> Void
    var onRepeat: (() -> Void)?
    @State private var selectedSet: Int?

    private var config: TimerConfiguration { data.configuration }
    private var emom: Bool { config.timerType == .emom }
    private var work: Double {
        data.setDurations.reduce(0) { $0 + $1.workingTime }
    }
    private var tone: Color { config.timerType.summaryAccent }
    enum Presentation { case finished, history, preview }
    var presentation: Presentation = .finished
    private var historyPreview: Bool { presentation == .preview }

    private var savedDate: String {
        let date = data.timestamp
        let time = date.formatted(date: .omitted, time: .shortened)
        if Calendar.current.isDateInToday(date) { return "Today · " + time }
        if Calendar.current.isDateInYesterday(date) { return "Yesterday · " + time }
        return date.formatted(date: .abbreviated, time: .shortened)
    }

    private func clock(_ seconds: Double) -> String {
        let value = Int(seconds.rounded())
        return String(format: "%02d:%02d", value / 60, value % 60)
    }

    private var prescription: String {
        guard let seconds = config.totalDurationSeconds else { return "No time cap" }
        let length = seconds % 60 == 0 ? "\(seconds / 60) min" : clock(Double(seconds))
        if config.timerType == .forTime {
            return length + (config.numSets > 1 ? " cap per set" : " cap")
        }
        return config.numSets > 1 ? "\(config.numSets) × " + length : length
    }

    private var headline: (value: String, title: String) {
        switch config.timerType {
        case .amrap: return ("\(data.loggedRounds)", "ROUNDS LOGGED")
        case .forTime: return (clock(work), "TOTAL WORK TIME")
        case .emom: return ("\(data.elapsedIntervals)", "FULL INTERVALS ELAPSED")
        }
    }

    @ViewBuilder var body: some View {
        if historyPreview {
            preview
        } else {
            fullSummary
        }
    }

    private var preview: some View {
        VStack(spacing: 8) {
            HStack {
                Text(config.timerType.displayName).foregroundColor(tone).bold()
                Text(prescription)
                Spacer()
                Text(savedDate)
                    .foregroundColor(.secondary).font(.system(size: 16))
            }
            .font(.system(size: 20))
            .lineLimit(1)
            Divider()
            ScrollView {
                VStack(spacing: 12) {
                    resultMetrics
                    details
                }
            }
        }
        .monospacedDigit()
        .minimumScaleFactor(0.7)
    }

    private var fullSummary: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width > proxy.size.height && proxy.size.width >= 940
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Text(config.timerType.displayName).foregroundColor(tone)
                    Text(prescription)
                    Spacer()
                    Text(data.wasCompleted ? "✓  Complete" : "Saved · Ended early")
                        .font(.system(size: 19)).foregroundColor(.secondary)
                }
                .font(.system(size: 22, weight: .semibold))
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                .padding(.vertical, 19)
                if presentation == .history {
                    Text(savedDate).foregroundColor(.secondary).padding(.bottom, 10)
                }
                Divider()
                ScrollView {
                    if wide {
                        HStack(alignment: .top, spacing: 42) {
                            overview.frame(width: proxy.size.width * 0.40)
                            details
                        }
                    } else {
                        VStack(spacing: 11) {
                            overview
                            details
                        }
                    }
                }
                .padding(.vertical, 12)
                actions
            }
            .padding(.horizontal, 30)
            .padding(.bottom, 14)
        }
        .background(Color(white: 0.02).ignoresSafeArea())
        .foregroundColor(.white)
        .preferredColorScheme(.dark)
        .monospacedDigit()
        .minimumScaleFactor(0.65)
        .onChange(of: data.id) { _ in selectedSet = nil }
    }

    private var actions: some View {
        HStack(spacing: 16) {
            if let onRepeat = onRepeat {
                Button(action: onRepeat) {
                    Label("Repeat", systemImage: "arrow.counterclockwise")
                        .frame(maxWidth: .infinity, minHeight: 70)
                        .background(Color(white: 0.15), in: RoundedRectangle(cornerRadius: 18))
                }
                .accessibilityLabel("Repeat this workout")
            }
            Button(action: onDismiss) {
                Label("Done", systemImage: "checkmark")
                    .frame(maxWidth: .infinity, minHeight: 70)
                    .background(tone, in: RoundedRectangle(cornerRadius: 18))
                    .foregroundColor(.black)
            }
            .accessibilityLabel(presentation == .history ? "Return to history" : "Finish and return to home")
        }
        .font(.system(size: 23, weight: .semibold))
        .buttonStyle(.plain)
    }

    private func metric(_ label: String, _ value: String) -> some View {
        VStack(spacing: 3) {
            Text(label).font(.system(size: historyPreview ? 16 : 18)).foregroundColor(.secondary)
            Text(value).font(.system(size: historyPreview ? 25 : 29, weight: .semibold))
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func row(_ values: [String], header: Bool = false, delta: Double? = nil) -> some View {
        let change = delta ?? 0
        let changeColor: Color = change == 0 ? (header ? .secondary : .white) : (change > 0 ? .orange : .mint)
        return HStack(spacing: 4) {
            ForEach(values.indices, id: \.self) { index in
                Text(values[index])
                    .foregroundColor(index == 2 ? changeColor : (header ? .secondary : .white))
                    .frame(maxWidth: .infinity, alignment: index == 0 ? .leading : .trailing)
            }
        }
        .lineLimit(1)
        .font(.system(size: historyPreview ? (header ? 16 : 18) : (header ? 18 : 21)))
        .frame(minHeight: historyPreview || header ? 30 : 35)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var resultMetrics: some View {
        VStack(spacing: 0) {
            Text(headline.value)
                .font(.system(size: historyPreview ? 82 : 116, weight: .bold))
                .lineLimit(1).foregroundColor(tone)
            Text(headline.title).font(.system(size: historyPreview ? 16 : 19, weight: .semibold))
                .tracking(2).foregroundColor(Color(white: 0.83))
        }
        .accessibilityElement(children: .combine)
        HStack(spacing: 0) {
            if config.timerType == .forTime {
                metric("Rounds", "\(data.loggedRounds)")
            } else {
                metric("Work", clock(work))
            }
            Divider()
            metric("Rest", clock(data.setDurations.reduce(0) { $0 + $1.restTime }))
            Divider()
            metric("Total time", clock(data.duration))
        }
        .padding(.vertical, historyPreview ? 10 : 17)
        .background(Color(white: 0.10), in: RoundedRectangle(cornerRadius: 18))
    }

    private var overview: some View {
        let mixed = data.setDurations.contains { $0.endedEarly != true }
        return VStack(spacing: 20) {
            resultMetrics
            VStack(spacing: 0) {
                row(["Set", emom ? "Full intervals" : "Rounds", "Work", "Rest"], header: true)
                ForEach(data.setDurations, id: \.setNumber) { set in
                    let count = emom ? "\(data.fullIntervals(in: set)) / \(config.numIntervals ?? 0)"
                        : "\(data.splits(in: set.setNumber).count)"
                    let early = set.endedEarly == true && mixed
                    row(["\(set.setNumber)" + (early ? " · Early" : ""), count, clock(set.workingTime),
                         set.restTime > 0 ? clock(set.restTime) : "—"])
                }
            }
            Divider()
        }
    }

    @ViewBuilder private var details: some View {
        if emom {
            intervals
        } else {
            let sets = data.recordedSets
            let current = selectedSet ?? sets.first ?? 1
            let stats = SummarySplits(rounds: data.splits(in: current))
            VStack(spacing: historyPreview ? 6 : 9) {
                HStack {
                    Text("Round splits").font(.system(size: 24, weight: .bold))
                    Spacer()
                    if sets.count > 1 {
                        Text("Set \(current) of \(sets.count)").foregroundColor(tone)
                    }
                }
                .font(.system(size: 20, weight: .semibold))
                if sets.count > 1 { selector(sets, current: current) }
                if let avg = stats.average {
                    let times = stats.rounds.map(\.splitTime)
                    HStack {
                        metric("Fastest", clock(times.min() ?? avg))
                        Divider()
                        metric("Average", clock(avg))
                        Divider()
                        metric("Slowest", clock(times.max() ?? avg))
                    }
                    row(["Round", "Split", "vs. prior", "Set elapsed"], header: true)
                    Divider()
                    LazyVStack(spacing: 1) {
                        ForEach(stats.rounds.indices, id: \.self) { i in
                            let split = stats.rounds[i]
                            let change = stats.delta(at: i)?.rounded()
                            row(["\(i + 1)", clock(split.splitTime), deltaLabel(change),
                                 split.setElapsed.map(clock) ?? "—"], delta: change)
                        }
                    }
                } else {
                    Text("No rounds logged").foregroundColor(.secondary).padding()
                }
            }
            .padding(.vertical, 5)
        }
    }

    private func deltaLabel(_ value: Double?) -> String {
        guard let value = value else { return "—" }
        if value == 0 { return "0s" }
        return (value > 0 ? "+" : "−") + "\(Int(abs(value)))s"
    }

    private func selector(_ sets: [Int], current: Int) -> some View {
        GeometryReader { geo in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(sets, id: \.self) { number in
                        let count = data.splits(in: number).count
                        Button { selectedSet = number } label: {
                            VStack(spacing: 2) {
                                Text("Set \(number)").font(.system(size: 22, weight: .semibold))
                                Text(count == 1 ? "1 round" : "\(count) rounds")
                                    .font(.system(size: 17)).opacity(0.82)
                            }
                            .frame(width: max(126, (geo.size.width - 4) / CGFloat(sets.count) - 6), height: historyPreview ? 62 : 72)
                            .foregroundColor(number == current ? .black : .white)
                            .background(number == current ? tone : Color.clear, in: RoundedRectangle(cornerRadius: 14))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(count == 1 ? "Set \(number), 1 round" : "Set \(number), \(count) rounds")
                        .accessibilityAddTraits(number == current ? .isSelected : [])
                    }
                }
                .padding(5)
            }
        }
        .frame(height: historyPreview ? 72 : 82)
        .background(Color(white: 0.12), in: RoundedRectangle(cornerRadius: 18))
    }

    private var intervals: some View {
        let seconds = max(1, config.intervalDurationSeconds ?? 60)
        let limit = max(1, config.numIntervals ?? 1)
        let sameDuration = data.setDurations.count > 1 && data.setDurations.allSatisfy {
            $0.workingTime == data.setDurations.first?.workingTime
        }
        return VStack(spacing: sameDuration ? 31 : 17) {
            HStack {
                Text("Interval breakdown").font(.system(size: 24, weight: .bold))
                Spacer()
                Text("\(seconds)s each")
            }
            ForEach(data.setDurations, id: \.setNumber) { set in
                let full = data.fullIntervals(in: set)
                let fraction = set.workingTime / Double(seconds) - Double(full)
                VStack(spacing: 16) {
                    HStack {
                        Text("Set \(set.setNumber)")
                        Spacer()
                        Text("\(full) of \(limit) full intervals")
                    }
                    GeometryReader { geo in
                        let gap = min(6, geo.size.width / CGFloat(limit) * 0.2)
                        let width = (geo.size.width + gap) / CGFloat(limit) - gap
                        HStack(spacing: gap) {
                            ForEach(0..<limit, id: \.self) { index in
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(Color(white: 0.19))
                                    .overlay(alignment: .leading) {
                                        tone.frame(width: width * min(1, max(0, Double(full - index) + fraction)))
                                    }
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                                    .frame(width: width)
                            }
                        }
                    }
                    .frame(height: 42)
                    .accessibilityHidden(true)
                    if !sameDuration {
                        intervalNote(set, seconds: seconds, shared: false)
                    }
                }
            }
            if sameDuration, let first = data.setDurations.first {
                intervalNote(first, seconds: seconds, shared: true)
            }
        }
        .font(.system(size: 21))
        .padding(.vertical, 18)
    }

    @ViewBuilder
    private func intervalNote(_ set: SetDuration, seconds: Int, shared: Bool) -> some View {
        let full = data.fullIntervals(in: set)
        let partial = Int(set.workingTime) - full * seconds
        if partial > 0 && full < (config.numIntervals ?? 0) {
            let prefix = shared ? "Each set ended" : "Ended"
            Text("\(prefix) \(partial)s into interval \(full + 1)")
                .font(.system(size: 17)).foregroundColor(.secondary)
        }
    }
}

extension TimerType {
    var summaryAccent: Color {
        switch self {
        case .amrap: return Color(red: 1, green: 0.616, blue: 0.22)
        case .forTime: return Color(red: 0.376, green: 0.686, blue: 1)
        case .emom: return Color(red: 0.267, green: 0.875, blue: 0.78)
        }
    }

}
