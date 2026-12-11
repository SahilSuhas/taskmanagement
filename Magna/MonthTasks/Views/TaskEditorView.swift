import SwiftUI
import SwiftData

struct TaskEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let task: TaskItem?
    var onSaved: ((TaskItem) -> Void)?
    /// Open with the microphone already listening (press-and-hold on +).
    var startListening = false
    private let original: Draft

    @State private var title: String
    @State private var notes: String
    @State private var date: Date
    @State private var hasTime: Bool
    @State private var reminder: ReminderChoice
    @State private var project: String
    @State private var quest: Quest
    @State private var duration: Int
    @State private var repeatRule: Repeat
    @State private var repeatEvery: Int
    @State private var askScope = false
    @State private var permissionDenied = false
    @State private var confirmDelete = false
    @State private var confirmDiscard = false
    @FocusState private var titleFocused: Bool
    @State private var listener = SpeechListener()
    /// The form as it was when listening started; each new transcript is applied on top of it.
    @State private var beforeVoice: Draft?
    @State private var filled: [VoiceFill] = []

    private let durations = [0, 15, 30, 50, 90, 120]

    init(task: TaskItem?, defaultDate: Date, startListening: Bool = false, onSaved: ((TaskItem) -> Void)? = nil) {
        self.task = task
        self.onSaved = onSaved
        self.startListening = startListening
        let fallback = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: defaultDate) ?? defaultDate
        let start = Draft(title: task?.title ?? "",
                          notes: task?.notes ?? "",
                          project: task?.project ?? "",
                          date: task?.dueDate ?? fallback,
                          hasTime: task?.hasTime ?? false,
                          reminder: ReminderChoice(rawValue: task?.reminderOffset ?? -1) ?? .none,
                          quest: task?.quest ?? .main,
                          duration: task?.durationMinutes ?? 0,
                          repeatRule: task?.repeats ?? .never,
                          repeatEvery: max(1, task?.repeatInterval ?? 1))
        original = start
        _title = State(initialValue: start.title)
        _notes = State(initialValue: start.notes)
        _date = State(initialValue: start.date)
        _hasTime = State(initialValue: start.hasTime)
        _reminder = State(initialValue: start.reminder)
        _project = State(initialValue: start.project)
        _quest = State(initialValue: start.quest)
        _duration = State(initialValue: start.duration)
        _repeatRule = State(initialValue: start.repeatRule)
        _repeatEvery = State(initialValue: start.repeatEvery)
    }

    /// Everything the form edits, so Cancel can tell whether there is anything to lose.
    private struct Draft: Equatable {
        var title, notes, project: String
        var date: Date
        var hasTime: Bool
        var reminder: ReminderChoice
        var quest: Quest
        var duration: Int
        var repeatRule: Repeat
        var repeatEvery: Int
    }

    private var isDirty: Bool {
        Draft(title: title, notes: notes, project: project, date: date, hasTime: hasTime,
              reminder: reminder, quest: quest, duration: duration,
              repeatRule: repeatRule, repeatEvery: repeatEvery) != original
    }

    /// A change to how it repeats always applies to the rest of the series.
    private var repeatChanged: Bool {
        repeatRule != original.repeatRule
            || (repeatRule.intervalUnit != nil && repeatEvery != original.repeatEvery)
    }

    private var isSeries: Bool { task?.isRepeating == true }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if task == nil {
                        VoiceCard(listener: listener, filled: filled, onMic: toggleMic)
                    }
                    TextField("Name your quest", text: $title, axis: .vertical)
                        .font(.system(size: 26, weight: .semibold))
                        .focused($titleFocused)
                        .padding(20)
                        .card()

                    questPicker
                    whenCard
                    reminderCard
                    detailsCard

                    if let task {
                        Button(role: .destructive) {
                            confirmDelete = true
                        } label: {
                            Text("Delete quest")
                                .font(.body.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 52)
                        }
                        .card()
                        .confirmationDialog("Delete \u{201C}\(task.title)\u{201D}?",
                                            isPresented: $confirmDelete, titleVisibility: .visible) {
                            Button(isSeries ? "Delete this quest only" : "Delete quest", role: .destructive) {
                                ReminderService.shared.cancel(task.id)
                                context.delete(task)
                                Haptics.heavy()
                                dismiss()
                            }
                            if isSeries {
                                Button("Delete this and upcoming", role: .destructive) {
                                    RepeatPlanner.endSeries(at: task, in: context)
                                    Haptics.heavy()
                                    dismiss()
                                }
                            }
                        } message: {
                            Text(isSeries ? "It repeats \(task.repeats.short(every: task.repeatInterval)). Finished ones stay in your history."
                                 : task.isDone ? "You'll lose the \(task.quest.xp) XP it earned." : "This can't be undone.")
                        }
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle(task == nil ? "New quest" : "Edit quest")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if isDirty { confirmDiscard = true } else { dismiss() }
                    }
                    .confirmationDialog(task == nil ? "Discard this quest?" : "Discard your changes?",
                                        isPresented: $confirmDiscard, titleVisibility: .visible) {
                        Button("Discard", role: .destructive) { dismiss() }
                        Button("Keep editing", role: .cancel) {}
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if isSeries && !repeatChanged {
                            askScope = true
                        } else {
                            Task { await save(upcoming: isSeries) }
                        }
                    }
                    .confirmationDialog("This quest repeats", isPresented: $askScope, titleVisibility: .visible) {
                        Button("Save for this quest only") { Task { await save(upcoming: false) } }
                        Button("Save for this and upcoming") { Task { await save(upcoming: true) } }
                        Button("Keep editing", role: .cancel) {}
                    }
                        .fontWeight(.semibold)
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear { if task == nil && !startListening { titleFocused = true } }
            .task {
                if task == nil && startListening { startVoice() }
            }
            .onDisappear { listener.stop() }
            .onChange(of: listener.transcript) { _, text in applyVoice(text) }
        }
        .interactiveDismissDisabled(isDirty)
        .preferredColorScheme(.light)
    }

    // MARK: Sections

    private var questPicker: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("How big is it?")
                .font(.headline)
                .foregroundStyle(Theme.ink)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                ForEach(Quest.allCases) { item in
                    QuestTile(quest: item, selected: quest == item)
                        .onTapGesture {
                            Haptics.tap()
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { quest = item }
                        }
                }
            }
        }
        .padding(16)
        .card()
    }

    private var whenCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            DatePicker("Date", selection: $date, displayedComponents: .date)
                .padding(.vertical, 10)
            Divider()
            Toggle("Set a time", isOn: $hasTime.animation(.snappy))
                .padding(.vertical, 10)
            if hasTime {
                Divider()
                DatePicker("Time", selection: $date, displayedComponents: .hourAndMinute)
                    .padding(.vertical, 10)
            }
            Divider()
            repeatRows
            Divider()
            Text("Takes about")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
                .padding(.top, 12)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(durationOptions, id: \.self) { minutes in
                        Button {
                            Haptics.tap()
                            withAnimation(.snappy) { duration = minutes }
                        } label: {
                            Text(minutes == 0 ? "—" : "\(minutes) min")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(duration == minutes ? Color.white : Theme.ink)
                                .padding(.horizontal, 14)
                                .frame(minWidth: 44, minHeight: 40)
                                .background(duration == minutes ? Theme.ink2 : Theme.chipOnBg,
                                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 10)
            }
            .scrollIndicators(.hidden)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 6)
        .card()
    }

    /// The usual lengths, plus a spoken one that isn't among them.
    private var durationOptions: [Int] {
        durations.contains(duration) ? durations : (durations + [duration]).sorted()
    }

    // MARK: Voice

    private var currentDraft: Draft {
        Draft(title: title, notes: notes, project: project, date: date, hasTime: hasTime,
              reminder: reminder, quest: quest, duration: duration,
              repeatRule: repeatRule, repeatEvery: repeatEvery)
    }

    private func restore(_ d: Draft) {
        title = d.title; notes = d.notes; project = d.project
        date = d.date; hasTime = d.hasTime; reminder = d.reminder
        quest = d.quest; duration = d.duration
        repeatRule = d.repeatRule; repeatEvery = d.repeatEvery
    }

    private func toggleMic() {
        if listener.isListening {
            listener.stop()
        } else {
            startVoice()
        }
    }

    private func startVoice() {
        titleFocused = false
        listener.clearBlock()
        beforeVoice = currentDraft
        withAnimation(.snappy) { filled = [] }
        Task { await listener.start() }
    }

    /// Re-reads the whole sentence each time it grows, so later words can correct earlier guesses.
    private func applyVoice(_ text: String) {
        guard let base = beforeVoice, !text.isEmpty else { return }
        let heard = VoiceParser.parse(text)
        var fills: [VoiceFill] = []
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
            restore(base)
            if !heard.title.isEmpty { title = heard.title }
            if let day = heard.date {
                date = day
                hasTime = heard.hasTime
                let dayText = day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
                let timeText = heard.hasTime ? ", " + day.formatted(date: .omitted, time: .shortened) : ""
                fills.append(VoiceFill(id: "date", symbol: "calendar", text: dayText + timeText))
            }
            if let raw = heard.repeatRaw, let rule = Repeat(rawValue: raw) {
                repeatRule = rule
                repeatEvery = rule.intervalUnit == nil ? 1 : max(1, heard.repeatInterval)
                let short = rule.short(every: repeatEvery)
                fills.append(VoiceFill(id: "repeat", symbol: "repeat", text: short.prefix(1).uppercased() + short.dropFirst()))
            }
            if let minutes = heard.reminderOffset {
                reminder = ReminderChoice.nearest(to: minutes)
                fills.append(VoiceFill(id: "remind", symbol: "bell.fill", text: reminder.label))
            }
            if let raw = heard.questRaw, let level = Quest(rawValue: raw) {
                quest = level
                fills.append(VoiceFill(id: "quest", symbol: level.symbol, text: level.name))
            }
            if let minutes = heard.durationMinutes, minutes > 0 {
                duration = minutes
                fills.append(VoiceFill(id: "duration", symbol: "clock", text: "\(minutes) min"))
            }
            filled = fills
        }
    }

    @ViewBuilder
    private var repeatRows: some View {
        HStack {
            Label("Repeat", systemImage: "repeat")
                .foregroundStyle(Theme.ink)
            Spacer()
            Picker("Repeat", selection: $repeatRule.animation(.snappy)) {
                ForEach(Repeat.allCases) { Text($0.label).tag($0) }
            }
            .labelsHidden()
        }
        .padding(.vertical, 6)
        .onChange(of: repeatRule) { _, rule in
            if rule == .everyNDays && repeatEvery < 2 { repeatEvery = 2 }
            if rule.intervalUnit == nil { repeatEvery = 1 }
        }
        if let unit = repeatRule.intervalUnit {
            Stepper(value: $repeatEvery, in: 1...30) {
                Text("Every \(repeatEvery) \(repeatEvery == 1 ? String(unit.dropLast()) : unit)")
                    .contentTransition(.numericText(value: Double(repeatEvery)))
            }
            .padding(.vertical, 4)
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
        if repeatRule != .never {
            Text(nextDatesText)
                .font(.footnote)
                .foregroundStyle(Theme.muted)
                .padding(.bottom, 8)
                .transition(.opacity)
        }
    }

    /// "Next: Fri 12 Dec, Sat 13 Dec, Sun 14 Dec …"
    private var nextDatesText: String {
        var dates = [date]
        for _ in 0..<2 {
            dates.append(repeatRule.next(after: dates.last!, every: repeatEvery))
        }
        let list = dates.map { $0.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) }
        return "Next: " + list.joined(separator: ", ") + " …"
    }

    private var reminderCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("Remind me", systemImage: "bell.fill")
                    .foregroundStyle(Theme.ink)
                Spacer()
                Picker("Remind me", selection: $reminder) {
                    ForEach(ReminderChoice.allCases) { Text($0.label).tag($0) }
                }
                .labelsHidden()
            }
            if permissionDenied {
                Text("Notifications are off for Magna. Turn them on in Settings → Notifications.")
                    .font(.footnote)
                    .foregroundStyle(Quest.boss.fg)
            } else if reminder != .none && !hasTime {
                Text("No time set, so it counts back from 9:00 AM that day.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(18)
        .card()
    }

    private var detailsCard: some View {
        VStack(spacing: 0) {
            TextField("Project (optional)", text: $project)
                .padding(.vertical, 14)
            Divider()
            TextField("Notes", text: $notes, axis: .vertical)
                .lineLimit(1...4)
                .padding(.vertical, 14)
        }
        .padding(.horizontal, 18)
        .card()
    }

    // MARK: Save

    /// `upcoming`: for a repeating quest, also re-make the copies after this one from it.
    @MainActor
    private func save(upcoming: Bool = false) async {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return }

        let due = hasTime ? date : Calendar.current.startOfDay(for: date)
        let item: TaskItem
        if let task {
            item = task
        } else {
            item = TaskItem(title: cleanTitle, dueDate: due)
            context.insert(item)
        }
        item.title = cleanTitle
        item.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        item.dueDate = due
        item.hasTime = hasTime
        item.reminderOffset = reminder.rawValue
        item.project = project.trimmingCharacters(in: .whitespacesAndNewlines)
        item.importance = quest.rawValue
        item.durationMinutes = duration
        item.repeatRaw = repeatRule.rawValue
        item.repeatInterval = repeatRule.intervalUnit == nil ? 1 : repeatEvery
        if repeatRule != .never && item.seriesID == nil {
            item.seriesID = UUID()      // a one-off that now repeats starts a new series
        }
        if upcoming {
            RepeatPlanner.dropUpcoming(after: item, in: context)
        }
        try? context.save()
        RepeatPlanner.fill(context)
        onSaved?(item)

        if reminder != .none {
            let allowed = await ReminderService.shared.requestPermission()
            if !allowed {
                permissionDenied = true
                return
            }
        }
        ReminderService.shared.rescheduleAll()
        Haptics.success()
        dismiss()
    }
}

struct QuestTile: View {
    let quest: Quest
    let selected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: quest.symbol)
                    .font(.headline)
                    .foregroundStyle(quest.fg)
                    .frame(width: 36, height: 36)
                    .background(selected ? Color.white : quest.soft, in: Circle())
                    .symbolEffect(.bounce, value: selected)
                Spacer()
                Text("+\(quest.xp) XP")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.muted)
            }
            Text(quest.name)
                .font(.headline)
                .foregroundStyle(Theme.ink)
            Text(quest.blurb)
                .font(.caption)
                .foregroundStyle(Theme.muted)
                .lineLimit(2, reservesSpace: true)
        }
        .padding(14)
        .background(selected ? quest.soft : Theme.chipOnBg,
                    in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(selected ? quest.tint : Color.clear, lineWidth: 2)
        )
        .scaleEffect(selected ? 1.03 : 1)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
