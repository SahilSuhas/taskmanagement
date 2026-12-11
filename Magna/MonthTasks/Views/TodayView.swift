import SwiftUI

struct TodayView: View {
    let tasks: [TaskItem]
    @Binding var selectedDay: Date
    var onEdit: (TaskItem) -> Void
    var onAdd: () -> Void
    var openJourney: () -> Void

    @AppStorage("playerName") private var name = "Sahil"
    @State private var renaming = false
    @State private var draftName = ""
    private let cal = Calendar.current

    private var dayTasks: [TaskItem] {
        tasks.filter { cal.isDate($0.dueDate, inSameDayAs: selectedDay) }
            .sorted(by: TaskItem.questOrder)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                header
                WeekStrip(selectedDay: $selectedDay, tasks: tasks)
                GoalCard(tasks: dayTasks, isToday: cal.isDateInToday(selectedDay))
                if dayTasks.isEmpty {
                    EmptyQuests(text: cal.isDateInToday(selectedDay) ? "Nothing planned today." : "Nothing planned this day.",
                                onAdd: onAdd)
                } else {
                    QuestList(tasks: dayTasks, onEdit: onEdit)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 110)
            .animation(.spring(response: 0.45, dampingFraction: 0.8), value: dayTasks.map(\.id))
        }
        .scrollIndicators(.hidden)
        .alert("What should we call you?", isPresented: $renaming) {
            TextField("Your name", text: $draftName)
                .textInputAutocapitalization(.words)
            Button("Save") {
                let clean = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !clean.isEmpty { name = String(clean.prefix(20)) }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button {
                Haptics.tap()
                draftName = name
                renaming = true
            } label: {
                HStack(spacing: 12) {
                    Text(String(name.prefix(1)).uppercased())
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .background(Theme.blue, in: Circle())
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Hello")
                            .font(.footnote)
                            .foregroundStyle(Theme.muted)
                        Text("\(name)!")
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Hello \(name). Change name")
            Spacer()
            Button(action: openJourney) {
                XPChip(xp: Stats.xp(tasks), streak: Stats.streak(tasks))
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 8)
    }
}

/// Month name with arrows, then a scrolling row of day chips (reference 2).
struct WeekStrip: View {
    @Binding var selectedDay: Date
    let tasks: [TaskItem]
    private let cal = Calendar.current

    private var days: [Date] {
        let start = cal.startOfMonth(for: selectedDay)
        let count = cal.range(of: .day, in: .month, for: start)?.count ?? 30
        return (0..<count).compactMap { cal.date(byAdding: .day, value: $0, to: start) }
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                arrow(-1)
                Spacer()
                HStack(spacing: 8) {
                    Text(selectedDay.formatted(.dateTime.month(.wide)).lowercased())
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                        .contentTransition(.numericText())
                    if !cal.isDateInToday(selectedDay) {
                        TodayPill {
                            withAnimation(.snappy) { selectedDay = cal.startOfDay(for: Date()) }
                        }
                    }
                }
                .animation(.snappy, value: cal.isDateInToday(selectedDay))
                Spacer()
                arrow(1)
            }
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(days, id: \.self) { day in
                            DayChip(day: day,
                                    isSelected: cal.isDate(day, inSameDayAs: selectedDay),
                                    isToday: cal.isDateInToday(day),
                                    open: openCount(on: day))
                                .id(day)
                                .onTapGesture {
                                    Haptics.tap()
                                    withAnimation(.snappy) { selectedDay = day }
                                }
                        }
                    }
                    .padding(.vertical, 4)
                }
                .scrollIndicators(.hidden)
                .onAppear {
                    // Wait one layout pass, or the strip stays parked on the 1st.
                    DispatchQueue.main.async {
                        proxy.scrollTo(cal.startOfDay(for: selectedDay), anchor: .center)
                    }
                }
                .onChange(of: selectedDay) { _, day in
                    withAnimation(.snappy) {
                        proxy.scrollTo(cal.startOfDay(for: day), anchor: .center)
                    }
                }
            }
        }
    }

    private func arrow(_ delta: Int) -> some View {
        Button {
            Haptics.tap()
            withAnimation(.snappy) {
                let next = cal.date(byAdding: .month, value: delta, to: cal.startOfMonth(for: selectedDay)) ?? selectedDay
                selectedDay = cal.isDate(next, equalTo: Date(), toGranularity: .month) ? cal.startOfDay(for: Date()) : next
            }
        } label: {
            Image(systemName: delta < 0 ? "chevron.left" : "chevron.right")
                .font(.headline)
                .foregroundStyle(Theme.ink)
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel(delta < 0 ? "Previous month" : "Next month")
    }

    private func openCount(on day: Date) -> Int {
        tasks.filter { !$0.isDone && cal.isDate($0.dueDate, inSameDayAs: day) }.count
    }
}

struct DayChip: View {
    let day: Date
    let isSelected: Bool
    let isToday: Bool
    let open: Int

    var body: some View {
        VStack(spacing: 4) {
            Text(day.formatted(.dateTime.weekday(.abbreviated)).lowercased())
                .font(.subheadline)
                .foregroundStyle(isSelected ? Theme.ink : Theme.muted)
            Text(day.formatted(.dateTime.day()))
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(isSelected ? Theme.ink : Theme.ink.opacity(0.7))
            Circle()
                .fill(open > 0 ? (isToday ? Quest.boss.tint : Theme.blue) : Color.clear)
                .frame(width: 5, height: 5)
        }
        .frame(width: 54, height: 84)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(isSelected ? Color.white : Theme.chipOnBg)
                .shadow(color: .black.opacity(isSelected ? 0.08 : 0), radius: 8, y: 4)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(isToday && !isSelected ? Theme.blue.opacity(0.45) : Color.clear, lineWidth: 1.5)
        )
        .scaleEffect(isSelected ? 1.05 : 1)
        .offset(y: isSelected ? -2 : 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(day.formatted(date: .complete, time: .omitted)), \(open) open")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// "today's goal 70%" card with a dot per quest that fills as you go.
struct GoalCard: View {
    let tasks: [TaskItem]
    let isToday: Bool

    private var done: Int { tasks.filter(\.isDone).count }
    private var percent: Int {
        tasks.isEmpty ? 0 : Int((Double(done) / Double(tasks.count) * 100).rounded())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top) {
                Text(isToday ? "today's quests\ngoal" : "quests\ngoal")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                Spacer()
                Text("\(done)/\(tasks.count) completed")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.ink)
                    .contentTransition(.numericText(value: Double(done)))
            }
            HStack(alignment: .center) {
                Text("\(percent)%")
                    .font(.system(size: 84, weight: .regular))
                    .tracking(-3)
                    .foregroundStyle(Theme.ink)
                    .contentTransition(.numericText(value: Double(percent)))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .modifier(ShineSweep(trigger: percent == 100 && !tasks.isEmpty))
                    .overlay(alignment: .topTrailing) {
                        if percent == 100 && !tasks.isEmpty {
                            Image(systemName: "sparkles")
                                .font(.title3.weight(.bold))
                                .foregroundStyle(Theme.blue)
                                .offset(x: 18, y: 4)
                                .transition(.scale(scale: 0.2).combined(with: .opacity))
                                .symbolEffect(.bounce, value: percent)
                        }
                    }
                Spacer(minLength: 12)
                DotGrid(total: tasks.count, done: done)
            }
        }
        .padding(22)
        .card(radius: 32)
        .animation(.spring(response: 0.5, dampingFraction: 0.7), value: done)
    }
}

struct DotGrid: View {
    let total: Int
    let done: Int

    var body: some View {
        let count = min(max(total, 1), 15)
        let columns = min(5, count)
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(22), spacing: 6), count: columns), spacing: 6) {
            ForEach(0..<count, id: \.self) { index in
                Circle()
                    .fill(index < done ? Theme.blue : Theme.chip)
                    .frame(width: 22, height: 22)
                    .scaleEffect(index < done ? 1 : 0.85)
                    .animation(.spring(response: 0.4, dampingFraction: 0.45).delay(Double(index) * 0.03), value: done)
            }
        }
        .frame(width: CGFloat(columns) * 28)
        .accessibilityHidden(true)
    }
}
