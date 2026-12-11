import SwiftUI

struct CalendarView: View {
    let tasks: [TaskItem]
    @Binding var selectedDay: Date
    var onEdit: (TaskItem) -> Void
    /// New quest on `selectedDay`.
    var onAdd: () -> Void
    /// Show `selectedDay` in the Today tab.
    var openDay: () -> Void

    @State private var month: Date = Calendar.current.startOfMonth(for: Date())
    @State private var direction: Double = 1
    @State private var plusSpin = 0.0
    private let cal = Calendar.current

    private var monthTasks: [TaskItem] {
        tasks.filter { cal.isDate($0.dueDate, equalTo: month, toGranularity: .month) }
    }

    private var dayTasks: [TaskItem] {
        tasks.filter { cal.isDate($0.dueDate, inSameDayAs: selectedDay) }.sorted(by: TaskItem.questOrder)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header

                ZStack {
                    LimeCalendar(month: month,
                                 selectedDay: $selectedDay,
                                 tasks: monthTasks,
                                 onReselect: { openDay() },
                                 onAdd: { day in
                                     selectedDay = day
                                     onAdd()
                                 },
                                 onOpen: { day in
                                     selectedDay = day
                                     openDay()
                                 })
                        .id(month)
                        .transition(AnyTransition.asymmetric(insertion: .flip(direction), removal: .flip(-direction)))
                }
                .gesture(
                    DragGesture(minimumDistance: 30).onEnded { value in
                        if value.translation.width < -60 { shift(1) }
                        if value.translation.width > 60 { shift(-1) }
                    }
                )

                // The picked day sits right under the grid, so a tap shows its quests at once.
                dayHeader
                    .padding(.top, 4)
                Group {
                    if dayTasks.isEmpty {
                        EmptyQuests(text: "Nothing planned this day.", onAdd: onAdd)
                    } else {
                        QuestList(tasks: dayTasks, onEdit: onEdit)
                    }
                }
                .id(cal.startOfDay(for: selectedDay))
                .transition(.opacity.combined(with: .offset(y: 8)))

                MonthProgressCard(tasks: monthTasks)
                    .padding(.top, 8)

                HStack(spacing: 12) {
                    StatTile(title: "Boss fights",
                             value: monthTasks.filter { $0.quest == .boss && !$0.isDone }.count,
                             caption: "left this month",
                             filled: true)
                    StatTile(title: "Main quests",
                             value: monthTasks.filter { $0.quest == .main && !$0.isDone }.count,
                             caption: "left this month",
                             filled: false)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 110)
            .animation(.snappy, value: selectedDay)
            .animation(.spring(response: 0.45, dampingFraction: 0.8), value: dayTasks.map(\.id))
        }
        .scrollIndicators(.hidden)
        .onAppear { month = cal.startOfMonth(for: selectedDay) }
        .onChange(of: selectedDay) { _, day in
            // Follow the day when it moves to another month (Today pill, a saved quest).
            guard !cal.isDate(day, equalTo: month, toGranularity: .month) else { return }
            direction = day > month ? 1 : -1
            withAnimation(.spring(response: 0.55, dampingFraction: 0.85)) {
                month = cal.startOfMonth(for: day)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .bottom, spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Track your quests")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
                Text(month.formatted(.dateTime.month(.wide).year()))
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
            if !cal.isDateInToday(selectedDay) {
                TodayPill { selectedDay = cal.startOfDay(for: Date()) }
                    .padding(.bottom, 8)
            }
            roundButton("chevron.left", label: "Previous month") { shift(-1) }
            roundButton("chevron.right", label: "Next month") { shift(1) }
        }
        .padding(.top, 8)
        .animation(.snappy, value: cal.isDateInToday(selectedDay))
    }

    private var daySummary: String {
        let open = dayTasks.filter { !$0.isDone }.count
        let done = dayTasks.count - open
        let lead = cal.isDateInToday(selectedDay) ? "Today · "
            : cal.isDateInTomorrow(selectedDay) ? "Tomorrow · "
            : cal.isDateInYesterday(selectedDay) ? "Yesterday · " : ""
        if dayTasks.isEmpty { return lead + "nothing planned" }
        if open == 0 { return lead + "all \(done) done" }
        let xp = dayTasks.filter { !$0.isDone }.reduce(0) { $0 + $1.quest.xp }
        return lead + "\(open) open · \(done) done · \(xp) XP up for grabs"
    }

    private var dayHeader: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(selectedDay.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .contentTransition(.numericText())
                Text(daySummary)
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                    .contentTransition(.opacity)
            }
            Spacer(minLength: 0)
            roundButton("plus", label: "Add quest on this day", size: 40, fill: Theme.lime, spin: plusSpin) {
                Haptics.tap()
                withAnimation(.spring(response: 0.5, dampingFraction: 0.5)) { plusSpin += 180 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { onAdd() }
            }
            roundButton("arrow.up.right", label: "Open this day", size: 40) {
                Haptics.tap()
                openDay()
            }
        }
    }

    private func roundButton(_ symbol: String, label: String, size: CGFloat = 48,
                             fill: Color = .white, spin: Double = 0, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(size < 48 ? .subheadline.weight(.bold) : .headline)
                .foregroundStyle(Theme.ink)
                .rotationEffect(.degrees(spin))
                .frame(width: size, height: size)
                .background(fill, in: Circle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
    }

    private func shift(_ delta: Int) {
        Haptics.tap()
        direction = delta > 0 ? 1 : -1
        withAnimation(.spring(response: 0.55, dampingFraction: 0.85)) {
            month = cal.date(byAdding: .month, value: delta, to: month) ?? month
            selectedDay = cal.isDate(month, equalTo: Date(), toGranularity: .month)
                ? cal.startOfDay(for: Date()) : month
        }
    }
}

/// Lime month card (reference 1, right screen).
struct LimeCalendar: View {
    let month: Date
    @Binding var selectedDay: Date
    let tasks: [TaskItem]
    /// Tapped the day that is already picked.
    var onReselect: () -> Void = {}
    var onAdd: (Date) -> Void = { _ in }
    var onOpen: (Date) -> Void = { _ in }

    private let cal = Calendar.current
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)

    private var weekdays: [String] {
        let symbols = cal.shortStandaloneWeekdaySymbols.map { String($0.prefix(2)) }
        let first = cal.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    private var cells: [Date?] {
        let start = cal.startOfMonth(for: month)
        guard let range = cal.range(of: .day, in: .month, for: start) else { return [] }
        let lead = (cal.component(.weekday, from: start) - cal.firstWeekday + 7) % 7
        let days: [Date?] = range.compactMap { cal.date(byAdding: .day, value: $0 - 1, to: start) }
        return Array(repeating: nil, count: lead) + days
    }

    var body: some View {
        let byDay = Dictionary(grouping: tasks) { cal.startOfDay(for: $0.dueDate) }
        VStack(spacing: 6) {
            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(Array(weekdays.enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.ink)
                        .frame(height: 32)
                }
            }
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                    if let day {
                        CalendarDayCell(day: day,
                                        isSelected: cal.isDate(day, inSameDayAs: selectedDay),
                                        isToday: cal.isDateInToday(day),
                                        tasks: byDay[day] ?? [])
                            .onTapGesture {
                                Haptics.tap()
                                if cal.isDate(day, inSameDayAs: selectedDay) {
                                    onReselect()
                                } else {
                                    withAnimation(.snappy) { selectedDay = day }
                                }
                            }
                            .contextMenu {
                                Button("New quest on \(day.formatted(.dateTime.day().month(.abbreviated)))",
                                       systemImage: "plus") { onAdd(day) }
                                Button("Open day", systemImage: "arrow.up.right") { onOpen(day) }
                            }
                    } else {
                        Color.clear.frame(height: 50)
                    }
                }
            }
        }
        .padding(12)
        .background(Theme.lime, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
}

private struct CalendarDayCell: View {
    let day: Date
    let isSelected: Bool
    let isToday: Bool
    let tasks: [TaskItem]

    var body: some View {
        let open = tasks.filter { !$0.isDone }
        let hasBoss = open.contains { $0.quest == .boss }
        let allDone = !tasks.isEmpty && open.isEmpty
        VStack(spacing: 4) {
            Text(day.formatted(.dateTime.day()))
                .font(.system(size: 17, weight: isSelected || isToday ? .semibold : .regular))
                .foregroundStyle(isSelected ? Color.white : Theme.ink)
            HStack(spacing: 2) {
                if allDone {
                    Image(systemName: "checkmark")
                        .font(.system(size: 8, weight: .heavy))
                        .foregroundStyle(isSelected ? Color.white : Theme.greenText)
                } else {
                    ForEach(0..<min(open.count, 4), id: \.self) { index in
                        Capsule()
                            .fill(isSelected ? Color.white : (hasBoss && index == 0 ? Quest.boss.tint : Theme.blue))
                            .frame(width: 5, height: 4)
                    }
                }
            }
            .frame(height: 8)
        }
        .frame(maxWidth: .infinity, minHeight: 50)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isSelected ? Theme.blue : (isToday ? Color.white : Color.clear))
        )
        .scaleEffect(isSelected ? 1.06 : 1)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(day.formatted(date: .complete, time: .omitted)), \(open.count) open")
        .accessibilityHint(isSelected ? "Opens this day" : "Shows this day's quests")
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }
}

/// "Working status" ruler from reference 1, as month progress.
struct MonthProgressCard: View {
    let tasks: [TaskItem]

    @State private var shown = false

    private var done: Int { tasks.filter(\.isDone).count }
    private var fraction: Double { tasks.isEmpty ? 0 : Double(done) / Double(tasks.count) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Month progress")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.ink)
            Text("\(done) of \(tasks.count) quests done")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
            GeometryReader { geo in
                let width = geo.size.width
                let filled = width * (shown ? fraction : 0)
                ZStack(alignment: .topLeading) {
                    Text("\(Int((fraction * 100).rounded()))%")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Theme.blue, in: Capsule())
                        .offset(x: min(max(filled - 22, 0), max(width - 48, 0)))
                    HStack(spacing: 0) {
                        ForEach(0..<30, id: \.self) { index in
                            Rectangle()
                                .fill(Theme.chip)
                                .frame(width: 1.5, height: index % 5 == 0 ? 26 : 16)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .offset(y: 30)
                    Capsule().fill(Theme.lime).frame(height: 6).offset(y: 64)
                    Capsule().fill(Theme.blue).frame(width: max(6, filled), height: 6).offset(y: 64)
                }
            }
            .frame(height: 72)
            .padding(.top, 8)
        }
        .padding(20)
        .card()
        .onAppear {
            withAnimation(.spring(response: 0.9, dampingFraction: 0.8).delay(0.15)) { shown = true }
        }
        .animation(.spring(response: 0.6, dampingFraction: 0.8), value: done)
    }
}

struct StatTile: View {
    let title: String
    let value: Int
    let caption: String
    let filled: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(.subheadline.weight(.medium))
            Text(String(format: "%02d", value))
                .font(.system(size: 40, weight: .semibold))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(value)))
            Text(caption)
                .font(.footnote)
                .opacity(0.75)
        }
        .foregroundStyle(filled ? Color.white : Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .card(filled ? Theme.blue : Color.white, radius: 26)
        .animation(.snappy, value: value)
    }
}
