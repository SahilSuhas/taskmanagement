#if DEBUG
import SwiftUI
import SwiftData

/// Sample quests for Xcode's canvas (⌥⌘↩ shows it). Lives in memory only, so it never
/// touches the quests on your phone or simulator.
@MainActor
enum PreviewData {
    static let container: ModelContainer = {
        let container = try! ModelContainer(for: TaskItem.self,
                                            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            let d = cal.date(byAdding: .day, value: day, to: today)!
            return cal.date(bySettingHour: hour, minute: minute, second: 0, of: d)!
        }
        let samples: [(String, Int, Date, Bool, Bool, Int)] = [
            // title, quest level, due, has time, done, repeat
            ("Ship the onboarding redesign", 0, at(0, 11), true, false, 0),
            ("Team standup", 1, at(0, 9, 30), true, true, 2),
            ("Water the plants", 2, at(0, 18), true, false, 4),
            ("Stretch for 10 minutes", 3, at(0, 7), false, true, 1),
            ("Pay rent", 0, at(3, 10), true, false, 5),
            ("Call mom", 1, at(1, 18), true, false, 0),
            ("Read 20 pages", 2, at(-1, 21), true, true, 0),
            ("Book dentist", 2, at(-2, 12), true, true, 0),
        ]
        for (title, level, due, hasTime, done, repeatRaw) in samples {
            let task = TaskItem(title: title, dueDate: due)
            task.importance = level
            task.hasTime = hasTime
            task.isDone = done
            task.doneAt = done ? due : nil
            task.reminderOffset = hasTime && !done ? 15 : -1
            if repeatRaw > 0 {
                task.repeatRaw = repeatRaw
                task.repeatInterval = repeatRaw == 4 ? 3 : 1
                task.seriesID = UUID()
            }
            context.insert(task)
        }
        return container
    }()

    static func reward(_ quest: Quest, streak: Int? = nil) -> Celebration.Reward {
        Celebration.Reward(quest: quest, title: "Ship the onboarding redesign", xp: quest.xp,
                           line: "The hard one's down. Everything else is downhill.",
                           streak: streak, origin: .zero)
    }
}

#Preview("App") {
    RootView()
        .tint(Theme.blue)
        .modelContainer(PreviewData.container)
}

#Preview("New quest") {
    TaskEditorView(task: nil, defaultDate: Date())
        .modelContainer(PreviewData.container)
}

#Preview("Gift cards") {
    ScrollView {
        VStack(spacing: 24) {
            ForEach(Quest.allCases) { quest in
                GiftCard(reward: PreviewData.reward(quest, streak: quest == .boss ? 3 : nil))
                    .frame(width: GiftCard.size.width, height: GiftCard.size.height)
            }
        }
        .padding(24)
    }
    .background(Theme.bg)
}
#endif
