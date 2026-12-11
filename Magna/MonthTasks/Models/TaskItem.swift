import Foundation
import SwiftData
import SwiftUI

@Model
final class TaskItem {
    var id: UUID = UUID()
    var title: String = ""
    var notes: String = ""
    /// The task's day, and its time when `hasTime` is true.
    var dueDate: Date = Date()
    var hasTime: Bool = false
    /// Minutes before the due time to remind. -1 means no reminder.
    var reminderOffset: Int = -1
    var project: String = ""
    /// Kept from v1 so existing stores open cleanly; importance replaces it.
    var isPriority: Bool = false
    /// Quest level, see `Quest`. 0 = Boss Fight … 3 = Breather.
    var importance: Int = 1
    /// Rough effort in minutes. 0 = not set.
    var durationMinutes: Int = 0
    var isDone: Bool = false
    var doneAt: Date?
    var createdAt: Date = Date()
    /// Repeat rule, see `Repeat`. 0 = a one-off quest.
    var repeatRaw: Int = 0
    /// The N in "every N days" / "every N weeks".
    var repeatInterval: Int = 1
    /// Shared by every copy of a repeating quest.
    var seriesID: UUID?
    /// The last day copies were made up to, so a copy you delete isn't made again.
    var seriesFilledThrough: Date?

    init(title: String, dueDate: Date) {
        self.id = UUID()
        self.title = title
        self.dueDate = dueDate
        self.createdAt = Date()
    }

    var quest: Quest { Quest(rawValue: importance) ?? .main }
    var hasReminder: Bool { reminderOffset >= 0 }
    var repeats: Repeat { Repeat(rawValue: repeatRaw) ?? .never }
    var isRepeating: Bool { repeats != .never && seriesID != nil }

    /// The next copy of a repeating quest, on `date` (time of day kept).
    func copy(on date: Date) -> TaskItem {
        let item = TaskItem(title: title, dueDate: date)
        item.notes = notes
        item.hasTime = hasTime
        item.reminderOffset = reminderOffset
        item.project = project
        item.importance = importance
        item.durationMinutes = durationMinutes
        item.repeatRaw = repeatRaw
        item.repeatInterval = repeatInterval
        item.seriesID = seriesID
        item.seriesFilledThrough = seriesFilledThrough
        return item
    }

    /// When the reminder should fire. Tasks with no time are anchored to 9:00 AM on their day.
    var reminderDate: Date? {
        guard hasReminder else { return nil }
        let anchor = hasTime
            ? dueDate
            : (Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: dueDate) ?? dueDate)
        return anchor.addingTimeInterval(TimeInterval(-reminderOffset * 60))
    }

    /// Open first, then the bigger quests, then by time.
    static func questOrder(_ a: TaskItem, _ b: TaskItem) -> Bool {
        if a.isDone != b.isDone { return !a.isDone }
        if a.importance != b.importance { return a.importance < b.importance }
        if a.hasTime != b.hasTime { return a.hasTime }
        if a.dueDate != b.dueDate { return a.dueDate < b.dueDate }
        return a.createdAt < b.createdAt
    }
}

/// Importance levels, named like a game instead of P0–P3.
enum Quest: Int, CaseIterable, Identifiable {
    case boss = 0, main, side, breather

    var id: Int { rawValue }

    var name: String {
        switch self {
        case .boss: return "Boss Fight"
        case .main: return "Main Quest"
        case .side: return "Side Quest"
        case .breather: return "Breather"
        }
    }

    var blurb: String {
        switch self {
        case .boss: return "Can't slip. Do it first."
        case .main: return "Moves the month forward."
        case .side: return "Good to get done."
        case .breather: return "Light. Whenever."
        }
    }

    var symbol: String {
        switch self {
        case .boss: return "flame.fill"
        case .main: return "bolt.fill"
        case .side: return "sparkles"
        case .breather: return "leaf.fill"
        }
    }

    var xp: Int {
        switch self {
        case .boss: return 50
        case .main: return 30
        case .side: return 15
        case .breather: return 5
        }
    }

    /// Must-dos vs nice-to-dos (the needs-vs-wants split).
    var isMustDo: Bool { self == .boss || self == .main }

    var tint: Color {
        switch self {
        case .boss: return Color(hex: 0xFF5A36)
        case .main: return Theme.blue
        case .side: return Color(hex: 0xA8C93A)
        case .breather: return Color(hex: 0x9AA0AA)
        }
    }

    var soft: Color {
        switch self {
        case .boss: return Color(hex: 0xFFE4DC)
        case .main: return Color(hex: 0xDDE6FF)
        case .side: return Theme.lime
        case .breather: return Color(hex: 0xEEEFF2)
        }
    }

    var fg: Color {
        switch self {
        case .boss: return Color(hex: 0xD9411E)
        case .main: return Color(hex: 0x2F5BD9)
        case .side: return Color(hex: 0x5A6B12)
        case .breather: return Color(hex: 0x6B7079)
        }
    }

    var confetti: [Color] {
        [tint, Theme.lime, Theme.blue, Theme.ink2, Color(hex: 0xFF5A36), .white]
    }
}

/// How a quest repeats.
enum Repeat: Int, CaseIterable, Identifiable {
    case never = 0, daily, weekdays, weekly, everyNDays, monthly

    var id: Int { rawValue }

    /// Name in the editor's picker.
    var label: String {
        switch self {
        case .never: return "Never"
        case .daily: return "Every day"
        case .weekdays: return "Weekdays"
        case .weekly: return "Every week"
        case .everyNDays: return "Every few days"
        case .monthly: return "Every month"
        }
    }

    /// Whether "every N" applies, and what N counts.
    var intervalUnit: String? {
        switch self {
        case .everyNDays: return "days"
        case .weekly: return "weeks"
        default: return nil
        }
    }

    /// Short form for the quest's tag, e.g. "daily", "every 3 days".
    func short(every n: Int) -> String {
        switch self {
        case .never: return ""
        case .daily: return "daily"
        case .weekdays: return "weekdays"
        case .weekly: return n > 1 ? "every \(n) weeks" : "weekly"
        case .everyNDays: return n > 1 ? "every \(n) days" : "daily"
        case .monthly: return "monthly"
        }
    }

    /// Monday to Friday, whatever the region's calendar calls the weekend
    /// (India's, for one, counts only Sunday).
    static func isWorkday(_ date: Date, _ cal: Calendar = .current) -> Bool {
        (2...6).contains(cal.component(.weekday, from: date))
    }

    /// The date of the next occurrence after `date`, same time of day.
    func next(after date: Date, every n: Int, calendar cal: Calendar = .current) -> Date {
        let step = max(1, n)
        switch self {
        case .never:
            return date
        case .daily:
            return cal.date(byAdding: .day, value: 1, to: date) ?? date
        case .everyNDays:
            return cal.date(byAdding: .day, value: step, to: date) ?? date
        case .weekly:
            return cal.date(byAdding: .day, value: 7 * step, to: date) ?? date
        case .monthly:
            return cal.date(byAdding: .month, value: 1, to: date) ?? date
        case .weekdays:
            var next = cal.date(byAdding: .day, value: 1, to: date) ?? date
            while !Self.isWorkday(next, cal) {
                next = cal.date(byAdding: .day, value: 1, to: next) ?? next
            }
            return next
        }
    }
}

enum ReminderChoice: Int, CaseIterable, Identifiable {
    case none = -1, atTime = 0, min5 = 5, min15 = 15, min30 = 30, hour1 = 60, day1 = 1440

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .none: return "None"
        case .atTime: return "At time of task"
        case .min5: return "5 min before"
        case .min15: return "15 min before"
        case .min30: return "30 min before"
        case .hour1: return "1 hour before"
        case .day1: return "1 day before"
        }
    }

    /// The listed choice closest to a spoken "N minutes before" (-1 = none).
    static func nearest(to minutes: Int) -> ReminderChoice {
        guard minutes >= 0 else { return .none }
        let options = allCases.filter { $0 != .none }
        return options.min { abs($0.rawValue - minutes) < abs($1.rawValue - minutes) } ?? .atTime
    }
}

/// XP, levels and streaks are derived from finished quests, so nothing extra is stored.
enum Stats {
    static let xpPerLevel = 250

    static func xp(_ tasks: [TaskItem]) -> Int {
        tasks.filter(\.isDone).reduce(0) { $0 + $1.quest.xp }
    }

    static func level(xp: Int) -> Int { xp / xpPerLevel + 1 }

    static func levelProgress(xp: Int) -> Double {
        Double(xp % xpPerLevel) / Double(xpPerLevel)
    }

    static func rank(level: Int) -> String {
        switch level {
        case 1: return "Rookie"
        case 2: return "Planner"
        case 3: return "Finisher"
        case 4: return "Closer"
        case 5...7: return "Machine"
        default: return "Legend"
        }
    }

    /// Days in a row (ending today, or yesterday if today has nothing yet) with at least one quest done.
    static func streak(_ tasks: [TaskItem]) -> Int {
        let cal = Calendar.current
        let days = Set(tasks.compactMap { task -> Date? in
            guard task.isDone, let doneAt = task.doneAt else { return nil }
            return cal.startOfDay(for: doneAt)
        })
        var day = cal.startOfDay(for: Date())
        if !days.contains(day), let yesterday = cal.date(byAdding: .day, value: -1, to: day) {
            day = yesterday
        }
        var count = 0
        while days.contains(day) {
            count += 1
            guard let prev = cal.date(byAdding: .day, value: -1, to: day) else { break }
            day = prev
        }
        return count
    }
}

extension Calendar {
    func startOfMonth(for date: Date) -> Date {
        self.date(from: dateComponents([.year, .month], from: date)) ?? startOfDay(for: date)
    }
}
