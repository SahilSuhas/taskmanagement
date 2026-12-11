import Foundation
import SwiftData

/// Repeating quests are stored as real quests, one per occurrence, so each can be
/// finished (and earn XP) on its own day. This keeps every series filled in a few
/// weeks ahead, and handles "this one" vs "this and upcoming" edits and deletes.
@MainActor
enum RepeatPlanner {
    /// How far ahead copies are made. Topped up each time the app opens.
    static let horizonDays = 21

    /// Adds the missing copies of every repeating series, up to the horizon.
    /// Days already in the past are skipped, never back-filled.
    static func fill(_ context: ModelContext, now: Date = Date()) {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        guard let end = cal.date(byAdding: .day, value: horizonDays + 1, to: today) else { return }

        let all = (try? context.fetch(FetchDescriptor<TaskItem>())) ?? []
        let series = Dictionary(grouping: all.filter { $0.seriesID != nil }) { $0.seriesID! }
        var made = 0
        for (_, items) in series {
            // The newest copy carries the latest edits and says whether the series still repeats.
            guard let latest = items.max(by: { $0.dueDate < $1.dueDate }), latest.repeats != .never else { continue }
            // Days up to here were made already; any missing ones were deleted on purpose.
            let through = items.compactMap(\.seriesFilledThrough).max() ?? latest.dueDate
            var date = latest.dueDate
            var newest: Date?
            for _ in 0..<500 {
                date = latest.repeats.next(after: date, every: latest.repeatInterval, calendar: cal)
                if date >= end { break }
                if date < today || date <= through { continue }
                context.insert(latest.copy(on: date))
                newest = date
                made += 1
            }
            if let newest {
                for item in items { item.seriesFilledThrough = newest }
            }
        }
        if made > 0 { try? context.save() }
    }

    /// Upcoming, unfinished copies in the same series, after `task`'s day.
    static func upcoming(after task: TaskItem, in context: ModelContext) -> [TaskItem] {
        guard let seriesID = task.seriesID else { return [] }
        let day = Calendar.current.startOfDay(for: task.dueDate)
        let descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.seriesID == seriesID })
        let siblings = (try? context.fetch(descriptor)) ?? []
        return siblings.filter { $0.id != task.id && !$0.isDone && $0.dueDate >= day }
    }

    /// Clears the copies after `task` so they can be re-made from it (used after a series edit).
    static func dropUpcoming(after task: TaskItem, in context: ModelContext) {
        for item in upcoming(after: task, in: context) {
            ReminderService.shared.cancel(item.id)
            context.delete(item)
        }
        // Let them be made again from this one.
        if let seriesID = task.seriesID {
            let descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.seriesID == seriesID })
            for item in (try? context.fetch(descriptor)) ?? [] { item.seriesFilledThrough = task.dueDate }
        }
    }

    /// "Delete this and upcoming": removes them and stops the series, keeping past finished copies as history.
    static func endSeries(at task: TaskItem, in context: ModelContext) {
        guard let seriesID = task.seriesID else { return }
        dropUpcoming(after: task, in: context)
        ReminderService.shared.cancel(task.id)
        context.delete(task)
        let descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.seriesID == seriesID })
        for item in (try? context.fetch(descriptor)) ?? [] {
            item.repeatRaw = Repeat.never.rawValue
        }
        try? context.save()
    }
}
