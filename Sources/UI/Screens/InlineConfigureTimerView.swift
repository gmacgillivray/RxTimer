import SwiftUI

struct InlineConfigureTimerView: View {
    @State private var configuration: TimerConfiguration
    @State private var previousCap: Int
    @State private var editor: Field?
    @Environment(\.horizontalSizeClass) private var horizontalSize
    @Environment(\.verticalSizeClass) private var verticalSize

    let onStart: (TimerConfiguration) -> Void
    let onCancel: () -> Void

    private enum Field: String {
        case work = "Time per set"
        case cap = "Cap per set"
        case interval = "Interval length"
        case rest = "Rest between sets"
    }

    init(configuration: TimerConfiguration, onStart: @escaping (TimerConfiguration) -> Void,
         onCancel: @escaping () -> Void) {
        _configuration = State(initialValue: configuration)
        _previousCap = State(initialValue: configuration.timeCapSeconds ?? 1200)
        self.onStart = onStart
        self.onCancel = onCancel
    }

    private var compact: Bool { horizontalSize == .compact || verticalSize == .compact }
    private var mode: TimerType { configuration.timerType }
    private var tone: Color { mode.summaryAccent }
    private var capped: Bool { configuration.timeCapSeconds != nil }
    private var rest: Int { configuration.restDurationSeconds ?? 0 }
    private let surface = Color(white: 0.105)
    private let muted = Color(white: 0.69)

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height && geo.size.width >= 640
            VStack(spacing: 0) {
                header
                Divider()
                if wide {
                    HStack(spacing: compact ? 14 : 34) {
                        VStack(spacing: 10) {
                            Spacer(minLength: 0)
                            preview
                            Spacer(minLength: 0)
                            if compact { start }
                        }
                        .frame(width: geo.size.width * (compact ? 0.39 : 0.42))
                        Divider().padding(.vertical, compact ? 8 : 32)
                        form(showPreview: false)
                    }
                } else {
                    form(showPreview: true)
                }
                if !wide || !compact { start }
            }
            .padding(.horizontal, compact ? 16 : 32)
        }
        .navigationBarHidden(true)
        .foregroundColor(.white)
        .background(Color(white: 0.02).ignoresSafeArea())
        .monospacedDigit()
        .buttonStyle(.plain)
    }

    private var header: some View {
        let icon = mode == .forTime ? "stopwatch" : mode == .amrap ? "flame.fill" : "clock.arrow.circlepath"
        let subtitle = mode == .forTime ? "Count up with optional time cap" :
            mode == .amrap ? "As Many Rounds As Possible" : "Every Minute On the Minute"
        return HStack(spacing: compact ? 10 : 17) {
            Image(systemName: icon)
                .font(.system(size: compact ? 20 : 26, weight: .semibold))
                .foregroundColor(tone)
                .frame(width: compact ? 42 : 58, height: compact ? 42 : 58)
                .background(tone.opacity(0.14), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(mode.displayName)
                    .font(.system(size: compact ? 24 : 34, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle).font(.system(size: compact ? 13 : 17)).foregroundColor(muted)
            }
            Spacer(minLength: 0)
            Button(action: onCancel) {
                Image(systemName: "xmark").font(.system(size: 17, weight: .semibold))
                    .frame(width: 44, height: 44).background(Color(white: 0.15), in: Circle())
            }
            .accessibilityLabel("Cancel")
        }
        .padding(.vertical, compact ? 8 : 20)
    }

    private var start: some View {
        Button { onStart(configuration) } label: {
            Label("Start Workout", systemImage: "play.fill")
                .font(.system(size: compact ? 19 : 23, weight: .semibold))
                .foregroundColor(.black)
                .frame(maxWidth: .infinity, minHeight: compact ? 52 : 70)
                .background(tone, in: RoundedRectangle(cornerRadius: compact ? 14 : 18))
        }
        .disabled(!configuration.isUsable)
        .opacity(configuration.isUsable ? 1 : 0.45)
        .padding(.bottom, compact ? 6 : 14)
    }

    private func clock(_ seconds: Int) -> String {
        if seconds >= 3600 {
            return String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
        }
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    private func metric(_ name: String, _ value: String) -> some View {
        VStack(spacing: compact ? 3 : 6) {
            Text(name).font(.system(size: compact ? 13 : 17)).foregroundColor(muted)
            Text(value).font(.system(size: compact ? 18 : 25, weight: .semibold))
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var preview: some View {
        let count = configuration.numSets
        let length = configuration.totalDurationSeconds
        let label = mode == .forTime ? (capped ? "TIME CAP PER SET" : "COUNT UP PER SET") : "WORK PER SET"
        return VStack(spacing: compact ? 12 : 28) {
            VStack(spacing: 4) {
                Text(length.map(clock) ?? "No cap")
                    .font(.system(size: compact ? 55 : (length == nil ? 92 : 108), weight: .bold))
                    .foregroundColor(tone)
                    .lineLimit(1).minimumScaleFactor(0.55)
                Text(label).font(.system(size: compact ? 12 : 17, weight: .semibold))
                    .tracking(2).foregroundColor(Color(white: 0.83))
            }
            .accessibilityElement(children: .combine)
            if count > 1 {
                HStack(spacing: 0) {
                    metric("Sets", String(count))
                    Divider().frame(height: compact ? 32 : 44)
                    metric("Total rest", clock((count - 1) * rest))
                    if let total = configuration.plannedWorkoutDurationSeconds {
                        Divider().frame(height: compact ? 32 : 44)
                        metric(mode == .forTime ? "Max time" : "Planned time", clock(total))
                    }
                }
                .frame(height: compact ? 62 : 94)
                .background(surface, in: RoundedRectangle(cornerRadius: 18))
                sequence(count: count, work: length.map(clock) ?? "Open")
            }
        }
    }

    private func sequence(count: Int, work: String) -> some View {
        GeometryReader { geo in
            let gap: CGFloat = compact ? 4 : 6
            let restWidth: CGFloat = compact ? 43 : 57
            let restSpace = rest == 0 ? gap : restWidth + gap * 2
            let width = (geo.size.width - CGFloat(count - 1) * restSpace) / CGFloat(count)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: gap) {
                    ForEach(1...count, id: \.self) { i in
                        if i > 1 && rest > 0 {
                            segment("Rest", clock(rest), work: false).frame(width: restWidth)
                        }
                        segment("Set \(i)", work, work: true).frame(width: max(compact ? 58 : 75, width))
                    }
                }
            }
        }
        .frame(height: compact ? 46 : 63)
    }

    private func segment(_ label: String, _ time: String, work: Bool) -> some View {
        VStack(spacing: compact ? 4 : 8) {
            Text(label).fontWeight(work ? .semibold : .regular).foregroundColor(work ? .white : muted)
            Capsule().fill(work ? tone : Color(white: 0.34)).frame(height: compact ? 6 : 8)
            Text(time).foregroundColor(muted)
        }
        .font(.system(size: compact ? 12 : 15))
        .lineLimit(1).minimumScaleFactor(0.65)
        .accessibilityElement(children: .combine)
    }

    private func form(showPreview: Bool) -> some View {
        GeometryReader { geo in
            ScrollViewReader { reader in
                ScrollView {
                    VStack(spacing: 0) {
                        Spacer(minLength: compact ? 10 : 16)
                        if showPreview {
                            preview
                            Spacer(minLength: compact ? 15 : 20)
                        }
                        VStack(alignment: .leading, spacing: compact ? 16 : 30) {
                            workSection
                            setsSection
                        }
                        .font(.system(size: compact ? 16 : 20, weight: .medium))
                        Spacer(minLength: compact ? 12 : 16)
                    }
                    .frame(minHeight: geo.size.height)
                }
                .onChange(of: editor) { field in
                    guard let field else { return }
                    withAnimation { reader.scrollTo(field, anchor: .center) }
                }
            }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 13) {
            Text(title).font(.system(size: compact ? 18 : 23, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0, content: content)
                .padding(.horizontal, compact ? 14 : 22)
                .background(surface, in: RoundedRectangle(cornerRadius: 19))
        }
    }

    @ViewBuilder private var workSection: some View {
        switch mode {
        case .amrap:
            section("Work duration") {
                duration(.work, seconds: configuration.durationSeconds ?? 600, presets: [300, 600, 900, 1200])
            }
        case .emom:
            section("Work intervals") {
                step("Intervals per set", value: configuration.numIntervals ?? 10, limit: 60) {
                    configuration.numIntervals = $0
                }
                Divider()
                duration(.interval, seconds: configuration.intervalDurationSeconds ?? 60)
            }
        case .forTime:
            section("Time cap") {
                HStack(spacing: 4) {
                    capOption(false)
                    capOption(true)
                }
                .padding(4).background(Color(white: 0.16), in: RoundedRectangle(cornerRadius: 14))
                .padding(.vertical, compact ? 9 : 17)
                if let cap = configuration.timeCapSeconds {
                    Divider()
                    duration(.cap, seconds: cap)
                } else {
                    Text("Finish each set when the work is done.")
                        .font(.system(size: compact ? 14 : 17)).foregroundColor(muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.bottom, compact ? 12 : 20)
                }
            }
        }
    }

    private func capOption(_ enabled: Bool) -> some View {
        let selected = enabled == capped
        return Button {
            guard !selected else { return }
            editor = nil
            if let cap = configuration.timeCapSeconds, cap > 0 { previousCap = cap }
            configuration.timeCapSeconds = enabled ? previousCap : nil
        } label: {
            Text(enabled ? "Time cap" : "No cap")
                .font(.system(size: compact ? 16 : 18, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: compact ? 44 : 48)
                .background(selected ? tone : .clear, in: RoundedRectangle(cornerRadius: 11))
                .foregroundColor(selected ? .black : .white)
                .contentShape(Rectangle())
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var setsSection: some View {
        section(configuration.numSets == 1 ? "Sets" : "Sets & rest") {
            step("Sets", value: configuration.numSets, limit: 10) { count in
                configuration.numSets = count
                if count > 1 && configuration.restDurationSeconds == nil { configuration.restDurationSeconds = 120 }
                if count == 1 && editor == .rest { editor = nil }
            }
            if configuration.numSets > 1 {
                Divider()
                duration(.rest, seconds: rest, presets: [0, 30, 60, 120])
            }
        }
    }

    private func step(_ title: String, value: Int, limit: Int, update: @escaping (Int) -> Void) -> some View {
        HStack {
            Text(title)
            Spacer(minLength: 4)
            ForEach([-1, 1], id: \.self) { delta in
                if delta == 1 {
                    Text(String(value)).font(.system(size: compact ? 21 : 27, weight: .semibold))
                        .frame(width: compact ? 30 : 56)
                }
                let allowed = (1...limit).contains(value + delta)
                Button { update(value + delta) } label: {
                    Image(systemName: delta == 1 ? "plus" : "minus")
                        .font(.system(size: compact ? 17 : 20, weight: .semibold)).foregroundColor(tone)
                        .frame(width: 46, height: 46).background(tone.opacity(0.14), in: Circle())
                }
                .disabled(!allowed).opacity(allowed ? 1 : 0.35)
                .accessibilityLabel((delta == 1 ? "Increase " : "Decrease ") + title)
            }
        }
        .frame(minHeight: compact ? 58 : 84)
    }

    private func update(_ field: Field, to seconds: Int) {
        switch field {
        case .work: configuration.durationSeconds = seconds
        case .cap: configuration.timeCapSeconds = seconds
        case .interval: configuration.intervalDurationSeconds = seconds
        case .rest: configuration.restDurationSeconds = seconds
        }
    }

    private func duration(_ field: Field, seconds: Int, presets: [Int] = []) -> some View {
        VStack(spacing: 0) {
            Button { editor = editor == field ? nil : field } label: {
                HStack(spacing: compact ? 8 : 14) {
                    Text(field.rawValue)
                    Spacer(minLength: 0)
                    Text(clock(seconds)).font(.system(size: compact ? 20 : 26, weight: .semibold)).foregroundColor(tone)
                    Image(systemName: "chevron.right").font(.system(size: 16, weight: .semibold))
                        .rotationEffect(.degrees(editor == field ? 90 : 0)).foregroundColor(muted)
                }
                .frame(minHeight: compact ? 52 : 76)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(field.rawValue)
            .accessibilityValue(clock(seconds))
            if editor == field {
                HStack(spacing: 0) {
                    wheel("Minutes", range: 0..<100, value: seconds / 60) { update(field, to: $0 * 60 + seconds % 60) }
                    wheel("Seconds", range: 0..<60, value: seconds % 60) { update(field, to: seconds / 60 * 60 + $0) }
                }
                if seconds == 0 && field != .rest {
                    Text("Choose a time above zero.").foregroundColor(.orange).font(.subheadline)
                }
            }
            if !presets.isEmpty {
                HStack(spacing: compact ? 6 : 10) {
                    ForEach(presets, id: \.self) { value in
                        let selected = seconds == value
                        Button {
                            update(field, to: value)
                            editor = nil
                        } label: {
                            Text(value == 0 ? "None" : value < 60 ? "\(value) sec" : "\(value / 60) min")
                                .font(.system(size: compact ? 14 : 17, weight: .semibold))
                                .lineLimit(1).minimumScaleFactor(0.8)
                                .foregroundColor(selected ? .black : .white)
                                .frame(maxWidth: .infinity, minHeight: compact ? 44 : 46)
                                .background(selected ? tone : Color(white: 0.17), in: RoundedRectangle(cornerRadius: 12))
                        }
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(.bottom, compact ? 12 : 20)
            }
        }
        .id(field)
    }

    private func wheel(_ title: String, range: Range<Int>, value: Int, set: @escaping (Int) -> Void) -> some View {
        Picker(title, selection: Binding(get: { value }, set: set)) {
            ForEach(range, id: \.self) { n in
                Text("\(n) " + (title == "Minutes" ? "min" : "sec")).tag(n)
            }
        }
        .pickerStyle(.wheel)
        .frame(maxWidth: .infinity)
        .frame(height: compact ? 140 : 180)
        .clipped()
    }
}
