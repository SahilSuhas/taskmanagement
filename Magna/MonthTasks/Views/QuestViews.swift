import SwiftUI
import SwiftData

/// One white sheet of quests with hairline gaps between them (reference 2).
struct QuestList: View {
    let tasks: [TaskItem]
    var onEdit: (TaskItem) -> Void

    @Environment(\.modelContext) private var context
    @Environment(Celebration.self) private var celebration
    /// Every quest, for XP / level / streak before and after a finish.
    @Query private var everything: [TaskItem]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(tasks.enumerated()), id: \.element.id) { index, task in
                QuestCard(task: task,
                          onComplete: { point in complete(task, at: point) },
                          onUndo: { reopen(task) },
                          onEdit: { onEdit(task) },
                          onDelete: { delete(task) })
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.92, anchor: .top).combined(with: .opacity).combined(with: .offset(y: -10)),
                        removal: .scale(scale: 0.9).combined(with: .opacity)))
                if index < tasks.count - 1 {
                    Rectangle().fill(Theme.bg).frame(height: 2)
                }
            }
        }
        .background(Color.white, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        .animation(.spring(response: 0.45, dampingFraction: 0.78), value: tasks.map(\.id))
    }

    private func complete(_ task: TaskItem, at point: CGPoint) {
        guard !task.isDone else { return }
        let xpBefore = Stats.xp(everything)
        let streakBefore = Stats.streak(everything)
        withAnimation(.spring(response: 0.5, dampingFraction: 0.82)) {
            task.isDone = true
            task.doneAt = Date()
        }
        ReminderService.shared.schedule(task)   // cancels its reminder
        Haptics.success()

        let streakAfter = Stats.streak(everything)
        let levelBefore = Stats.level(xp: xpBefore)
        let levelAfter = Stats.level(xp: xpBefore + task.quest.xp)
        var then: [Celebration.Moment] = []
        if levelAfter > levelBefore { then.append(.levelUp(level: levelAfter)) }
        if tasks.count >= 2 && tasks.allSatisfy(\.isDone) { then.append(.dayCleared(count: tasks.count)) }

        let screen = UIScreen.main.bounds
        let origin = point == .zero ? CGPoint(x: screen.midX, y: screen.maxY - 160) : point
        if point != .zero {
            celebration.burst(at: point, quest: task.quest, showXP: false)
        }
        // The metal card carries the XP up into the chip; level-up / day-cleared follow it.
        celebration.reward(for: task, from: origin,
                           streak: streakAfter > streakBefore ? streakAfter : nil,
                           then: then)
    }

    private func reopen(_ task: TaskItem) {
        withAnimation(.spring(response: 0.5, dampingFraction: 0.82)) {
            task.isDone = false
            task.doneAt = nil
        }
        ReminderService.shared.schedule(task)
    }

    private func delete(_ task: TaskItem) {
        ReminderService.shared.cancel(task.id)
        withAnimation { context.delete(task) }
    }
}

struct QuestCard: View {
    let task: TaskItem
    var onComplete: (CGPoint) -> Void
    var onUndo: () -> Void
    var onEdit: () -> Void = {}
    var onDelete: () -> Void = {}

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            // Tap / press-and-hold live on the text only, so the hold button
            // never fights the context menu or opens the editor.
            info
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture(perform: onEdit)
                .contextMenu {
                    Button(task.isDone ? "Reopen" : "Mark done", systemImage: "checkmark") {
                        if task.isDone { onUndo() } else { onComplete(.zero) }
                    }
                    Button("Edit", systemImage: "pencil", action: onEdit)
                    Button("Delete", systemImage: "trash", role: .destructive, action: onDelete)
                }
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("Opens the quest")
            HoldToCompleteButton(isDone: task.isDone,
                                 tint: task.quest.tint,
                                 onComplete: onComplete,
                                 onUndo: onUndo)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .opacity(task.isDone ? 0.75 : 1)
    }

    private var info: some View {
            VStack(alignment: .leading, spacing: 10) {
                FlowLayout(spacing: 6) {
                    if task.isDone {
                        Tag(text: "done", symbol: "checkmark", fg: Theme.greenText, bg: Theme.mint)
                    } else {
                        Tag(text: task.quest.name, symbol: task.quest.symbol, fg: task.quest.fg, bg: task.quest.soft)
                    }
                    if task.hasTime {
                        Tag(text: task.dueDate.formatted(date: .omitted, time: .shortened))
                    }
                    if task.durationMinutes > 0 {
                        Tag(text: "\(task.durationMinutes) min")
                    }
                    if task.isRepeating {
                        Tag(text: task.repeats.short(every: task.repeatInterval), symbol: "repeat", fg: Theme.muted)
                    }
                    if task.hasReminder && !task.isDone {
                        Tag(text: "", symbol: "bell.fill", fg: Theme.muted)
                    }
                }
                Text(task.title)
                    .font(.system(size: 24))
                    .foregroundStyle(task.isDone ? Theme.muted : Theme.ink)
                    .strikethrough(task.isDone, color: Theme.muted)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                if !task.project.isEmpty {
                    Text(task.project)
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
            }
    }
}

/// Empty day. The whole card is a button that starts a new quest on that day.
struct EmptyQuests: View {
    var text = "No quests here yet."
    var onAdd: (() -> Void)? = nil

    @State private var taps = 0

    var body: some View {
        Button {
            Haptics.tap()
            withAnimation(.spring(response: 0.5, dampingFraction: 0.5)) { taps += 1 }
            // Let the half-turn play before the sheet covers it.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { onAdd?() }
        } label: {
            VStack(spacing: 10) {
                Image(systemName: "plus")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Theme.ink)
                    .rotationEffect(.degrees(Double(taps) * 180))
                    .frame(width: 56, height: 56)
                    .background(Theme.lime, in: Circle())
                    .phaseAnimator([false, true]) { view, up in
                        // Slow breathing so the empty card invites a tap.
                        view.scaleEffect(up ? 1.06 : 1)
                    } animation: { _ in .easeInOut(duration: 1.6) }
                Text(text)
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                Text("Tap to add a quest.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 32)
            .card(radius: 32)
            .contentShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .disabled(onAdd == nil)
        .accessibilityLabel("\(text) Add a quest")
    }
}
