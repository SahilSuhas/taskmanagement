import Foundation
import SwiftData
import UserNotifications

/// Schedules local notifications for tasks and handles the
/// "Mark done" / "Snooze" buttons on them. No server or paid account needed.
final class ReminderService: NSObject, UNUserNotificationCenterDelegate {
    static let shared = ReminderService()

    static let categoryID = "TASK_REMINDER"
    static let doneAction = "MARK_DONE"
    static let snoozeAction = "SNOOZE_10"

    var container: ModelContainer?
    private let center = UNUserNotificationCenter.current()

    func setup() {
        center.delegate = self
        let done = UNNotificationAction(identifier: Self.doneAction, title: "Mark done", options: [])
        let snooze = UNNotificationAction(identifier: Self.snoozeAction, title: "Snooze 10 min", options: [])
        let category = UNNotificationCategory(identifier: Self.categoryID,
                                              actions: [done, snooze],
                                              intentIdentifiers: [],
                                              options: [])
        center.setNotificationCategories([category])
    }

    @discardableResult
    func requestPermission() async -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .denied:
            return false
        default:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        }
    }

    /// Replaces any pending reminder for this task with a fresh one (or none).
    func schedule(_ task: TaskItem) {
        cancel(task.id)
        guard !task.isDone, let fireDate = task.reminderDate, fireDate > Date() else { return }

        let content = UNMutableNotificationContent()
        content.title = task.title
        content.body = body(for: task)
        content.sound = .default
        content.categoryIdentifier = Self.categoryID
        content.userInfo = ["id": task.id.uuidString]

        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        center.add(UNNotificationRequest(identifier: task.id.uuidString, content: content, trigger: trigger))
    }

    /// iOS keeps at most 64 pending notifications per app. Repeating quests can make
    /// far more than that, so only the soonest ones are scheduled; the rest follow
    /// as time passes (this runs whenever the app opens or quests change).
    static let maxPending = 60

    @MainActor
    func rescheduleAll() {
        guard let container else { return }
        let now = Date()
        let tasks = ((try? container.mainContext.fetch(FetchDescriptor<TaskItem>())) ?? [])
            .filter { !$0.isDone && ($0.reminderDate ?? .distantPast) > now }
            .sorted { ($0.reminderDate ?? now) < ($1.reminderDate ?? now) }
        let keep = Array(tasks.prefix(Self.maxPending))
        let keepIDs = Set(keep.map(\.id.uuidString))
        center.getPendingNotificationRequests { [weak self] pending in
            // Drop task reminders that are no longer among the soonest (snoozes stay).
            let stale = pending.map(\.identifier).filter { !$0.hasSuffix("-snooze") && !keepIDs.contains($0) }
            self?.center.removePendingNotificationRequests(withIdentifiers: stale)
        }
        keep.forEach(schedule)
    }

    func cancel(_ id: UUID) {
        center.removePendingNotificationRequests(withIdentifiers: [id.uuidString, id.uuidString + "-snooze"])
    }

    private func body(for task: TaskItem) -> String {
        var parts: [String] = [task.quest.name]
        if !task.project.isEmpty { parts.append(task.project) }
        if task.hasTime {
            let time = task.dueDate.formatted(date: .omitted, time: .shortened)
            switch task.reminderOffset {
            case 0: parts.append("Due now, \(time)")
            case 1440: parts.append("Due tomorrow at \(time)")
            default: parts.append("\(task.reminderOffset) min left, due \(time)")
            }
        } else {
            parts.append("Due today")
        }
        return parts.joined(separator: " · ")
    }

    // MARK: - UNUserNotificationCenterDelegate

    /// Show the banner even while the app is open.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let content = response.notification.request.content
        let idString = content.userInfo["id"] as? String
        let action = response.actionIdentifier

        Task { @MainActor in
            defer { completionHandler() }
            guard let idString, let id = UUID(uuidString: idString) else { return }

            switch action {
            case Self.doneAction:
                self.markDone(id)
            case Self.snoozeAction:
                let snoozed = content.mutableCopy() as? UNMutableNotificationContent ?? UNMutableNotificationContent()
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 600, repeats: false)
                self.center.add(UNNotificationRequest(identifier: idString + "-snooze", content: snoozed, trigger: trigger))
            default:
                break
            }
        }
    }

    @MainActor
    private func markDone(_ id: UUID) {
        guard let container else { return }
        let context = container.mainContext
        let descriptor = FetchDescriptor<TaskItem>(predicate: #Predicate { $0.id == id })
        if let task = try? context.fetch(descriptor).first {
            task.isDone = true
            task.doneAt = Date()
            try? context.save()
        }
        cancel(id)
    }
}
