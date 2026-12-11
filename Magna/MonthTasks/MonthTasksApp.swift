import SwiftUI
import SwiftData

@main
struct MonthTasksApp: App {
    let container: ModelContainer = {
        do {
            return try ModelContainer(for: TaskItem.self)
        } catch {
            fatalError("Could not open the task store: \(error)")
        }
    }()

    init() {
        ReminderService.shared.container = container
        ReminderService.shared.setup()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .tint(Theme.blue)
        }
        .modelContainer(container)
    }
}
