import SwiftUI
import CoreData

struct WorkoutHistoryView: View {
    @Environment(\.managedObjectContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.calendar) private var calendar
    @FetchRequest(sortDescriptors: [NSSortDescriptor(keyPath: \Workout.timestamp, ascending: false)])
    private var workouts: FetchedResults<Workout>
    @State private var filter: TimerType?
    @State private var selection: NSManagedObjectID?
    @State private var pendingDelete: Workout?
    @State private var deleteFailed = false

    let onRepeat: (TimerConfiguration) -> Void

    private var filtered: [Workout] {
        guard let filter else { return Array(workouts) }
        return workouts.filter { $0.timerType == filter.rawValue }
    }

    var body: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width >= 940 && geometry.size.width > geometry.size.height
            let rows = filtered
            let selected = rows.first { $0.objectID == selection } ?? (wide ? rows.first : nil)
            ZStack {
                HStack(spacing: 0) {
                    browser(rows, wide: wide, selected: selected)
                        .frame(width: wide ? min(480, geometry.size.width * 0.42) : geometry.size.width)
                    if wide {
                        Divider()
                        if let selected {
                            detail(selected, wide: true)
                        } else {
                            Spacer()
                        }
                    }
                }
                .accessibilityHidden(!wide && selected != nil)
                if !wide, let selected {
                    detail(selected, wide: false)
                        .background(Color.black.ignoresSafeArea())
                }
            }
        }
        .foregroundColor(.white)
        .background(Color(white: 0.02).ignoresSafeArea())
        .preferredColorScheme(.dark)
        .alert("Delete workout?", isPresented: Binding(
            get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }
        ), presenting: pendingDelete) { workout in
            Button("Delete", role: .destructive) { delete(workout) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("This removes the workout and its splits from history.")
        }
        .alert("Couldn’t delete workout", isPresented: $deleteFailed) {
            Button("OK", role: .cancel) {}
        }
    }

    private func detail(_ workout: Workout, wide: Bool) -> some View {
        WorkoutDetailView(workout: workout, wide: wide, onBack: { selection = nil }, onRepeat: onRepeat)
            .id(workout.objectID)
    }

    private func browser(_ rows: [Workout], wide: Bool, selected: Workout?) -> some View {
        let inset: CGFloat = wide ? 22 : 30
        return VStack(spacing: 0) {
            HStack {
                Text("History").font(.system(size: 36, weight: .bold)).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 44, height: 44)
                        .background(Color(white: 0.15), in: Circle())
                }
                .accessibilityLabel("Close history")
            }
            .padding(.vertical, 16)
            .padding(.horizontal, inset)

            HStack(spacing: 3) {
                filterButton(nil)
                ForEach(TimerType.allCases, id: \.self) { filterButton($0) }
            }
            .padding(4)
            .background(Color(white: 0.10), in: RoundedRectangle(cornerRadius: 13))
            .padding(.horizontal, inset)
            .padding(.bottom, 6)

            if rows.isEmpty {
                Spacer()
                Image(systemName: "clock.arrow.circlepath").font(.largeTitle)
                Text(workouts.isEmpty ? "No workouts yet" : "No saved \(filter?.displayName ?? "") workouts")
                    .font(.headline).padding()
                Spacer()
            } else {
                historyList(rows, inset: inset, selected: wide ? selected : nil)
            }
        }
    }

    private func filterButton(_ mode: TimerType?) -> some View {
        Button {
            filter = mode
            selection = nil
        } label: {
            Text(mode?.displayName ?? "All")
                .font(.system(size: 16, weight: .semibold))
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 40)
                .foregroundColor(mode == filter ? .black : .white)
                .background(mode == filter ? Color.white : .clear, in: RoundedRectangle(cornerRadius: 10))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(mode == filter ? .isSelected : [])
    }

    @ViewBuilder private func historyList(_ rows: [Workout], inset: CGFloat, selected: Workout?) -> some View {
        let groups = Dictionary(grouping: rows) { calendar.startOfDay(for: $0.timestamp ?? .distantPast) }
        let list = List {
            ForEach(groups.keys.sorted(by: >), id: \.self) { day in
                dateHeading(day)
                    .listRowInsets(EdgeInsets(top: 14, leading: inset, bottom: 10, trailing: inset))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                ForEach(groups[day] ?? [], id: \.objectID) { workout in
                    Button { selection = workout.objectID } label: {
                        WorkoutHistoryRow(workout: workout, compact: selected != nil, selected: selected == workout)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("historyRow-\(workout.timerType ?? "unknown")")
                    .accessibilityAddTraits(selected == workout ? .isSelected : [])
                    .listRowInsets(EdgeInsets(top: 0, leading: inset, bottom: 8, trailing: inset))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .swipeActions {
                        Button(role: .destructive) { pendingDelete = workout } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .id(filter)
        if #available(iOS 16, *) { list.scrollContentBackground(.hidden) } else { list }
    }

    private func dateHeading(_ day: Date) -> some View {
        let today = calendar.isDateInToday(day)
        let yesterday = calendar.isDateInYesterday(day)
        return HStack {
            if today || yesterday {
                Text(today ? "Today" : "Yesterday")
                Spacer()
                Text(day.formatted(.dateTime.month().day())).font(.system(size: 16)).foregroundColor(.secondary)
            } else if day == calendar.startOfDay(for: .distantPast) {
                Text("Unknown date")
            } else if calendar.isDate(day, equalTo: Date(), toGranularity: .year) {
                Text(day.formatted(.dateTime.weekday(.wide).month().day()))
            } else {
                Text(day.formatted(date: .abbreviated, time: .omitted))
            }
        }
        .font(.system(size: 19, weight: .semibold))
        .accessibilityAddTraits(.isHeader)
    }

    private func delete(_ workout: Workout) {
        let id = workout.objectID
        // Isolate the delete so a failed save cannot affect the displayed history.
        let writer = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        writer.persistentStoreCoordinator = context.persistentStoreCoordinator
        do {
            writer.delete(try writer.existingObject(with: id))
            try writer.save()
            if selection == id { selection = nil }
        } catch {
            deleteFailed = true
        }
    }
}

private struct WorkoutHistoryRow: View {
    let workout: Workout
    let compact: Bool
    let selected: Bool

    private var mode: TimerType? { workout.timerType.flatMap(TimerType.init(rawValue:)) }
    private var color: Color { mode?.summaryAccent ?? .gray }

    private func clock(_ seconds: Double) -> String {
        let value = Int(seconds.rounded())
        return String(format: "%02d:%02d", value / 60, value % 60)
    }

    private func result(_ summary: WorkoutSummaryData?) -> (String, String) {
        guard let summary else { return (clock(workout.totalDurationSeconds), "total time") }
        switch summary.configuration.timerType {
        case .amrap: return ("\(summary.loggedRounds)", summary.loggedRounds == 1 ? "round" : "rounds")
        case .emom: return ("\(summary.elapsedIntervals)", summary.elapsedIntervals == 1 ? "full interval" : "full intervals")
        case .forTime: return (clock(summary.setDurations.reduce(0) { $0 + $1.workingTime }), "work time")
        }
    }

    var body: some View {
        let summary = workout.savedSummary
        let (score, label) = result(summary)
        GeometryReader { proxy in
            let compact = proxy.size.width < 570
            let small = proxy.size.width < 385
            HStack(spacing: compact ? 12 : 18) {
                if !small {
                    Image(systemName: mode == .amrap ? "flame.fill" : mode == .emom ? "clock.arrow.circlepath" : "stopwatch")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundColor(color)
                        .frame(width: 48, height: 48)
                        .background(color.opacity(0.13), in: Circle())
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 8) {
                        Text(mode?.displayName ?? workout.timerType ?? "Workout")
                            .font(.system(size: 21, weight: .semibold))
                        if !workout.wasCompleted {
                            Text("Ended early").font(.system(size: 14)).foregroundColor(.secondary)
                        }
                    }
                    HStack(spacing: 6) {
                        if let date = workout.timestamp { Text(date, style: .time) }
                        if let count = summary?.setDurations.count {
                            Text("·")
                            Text(count == 1 ? "1 set" : "\(count) sets")
                            if compact { Text("·"); Text(clock(workout.totalDurationSeconds) + " total") }
                        }
                    }
                    .font(.system(size: 15)).foregroundColor(.secondary)
                }
                Spacer(minLength: 0)
                if !compact && summary != nil {
                    VStack(spacing: 3) {
                        Text("Total time").font(.system(size: 16)).foregroundColor(.secondary)
                        Text(clock(workout.totalDurationSeconds)).font(.system(size: 21, weight: .semibold))
                    }.frame(width: 125)
                    Divider().frame(height: 38)
                }
                VStack(alignment: .trailing, spacing: 2) {
                    Text(score).font(.system(size: compact ? 26 : 31, weight: .bold)).foregroundColor(color)
                    Text(label).font(.system(size: 14)).foregroundColor(.secondary)
                }
                .frame(width: compact ? 90 : 128, alignment: .trailing)
                if !compact { Image(systemName: "chevron.right").foregroundColor(.secondary).accessibilityHidden(true) }
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, compact ? 14 : 20)
            .frame(width: proxy.size.width, height: proxy.size.height)
            .background(selected ? color.opacity(0.135) : Color(white: 0.10), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(selected ? color : .clear, lineWidth: 1.5))
        }
        .frame(height: compact ? 88 : 94)
        .monospacedDigit()
        .accessibilityElement(children: .combine)
    }
}
