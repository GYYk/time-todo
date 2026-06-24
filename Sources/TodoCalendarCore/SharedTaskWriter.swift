import Foundation
import EventKit
import os

public enum SharedTaskWriter {
    private static let logger = Logger(subsystem: "com.example.TodoCalendar", category: "SharedTaskWriter")

    @discardableResult
    public static func completeTask(idString: String) throws -> Bool {
        guard let id = UUID(uuidString: idString) else {
            return false
        }

        var tasks = try loadTasks()
        guard let index = tasks.firstIndex(where: { $0.id == id }) else {
            return false
        }

        guard !tasks[index].isCompleted else {
            return true
        }

        let now = Date()
        tasks[index].isCompleted = true
        tasks[index].completedAt = now
        tasks[index].updatedAt = now
        completeReminderIfPossible(identifier: tasks[index].reminderIdentifier, completedAt: now)
        try saveTasks(tasks)
        return true
    }

    private static func completeReminderIfPossible(identifier: String?, completedAt: Date) {
        guard let identifier else { return }
        let status = EKEventStore.authorizationStatus(for: .reminder)
        let hasAccess: Bool
        if #available(iOS 17.0, macOS 14.0, *) {
            hasAccess = status == .fullAccess || status == .authorized
        } else {
            hasAccess = status == .authorized
        }
        guard hasAccess else { return }

        let eventStore = EKEventStore()
        guard let reminder = eventStore.calendarItem(withIdentifier: identifier) as? EKReminder else { return }
        reminder.isCompleted = true
        reminder.completionDate = completedAt
        try? eventStore.save(reminder, commit: true)
    }

    private static func loadTasks() throws -> [TodoTask] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        guard let data = sharedTasksData() else {
            return []
        }
        return try decoder.decode([TodoTask].self, from: data)
    }

    private static func saveTasks(_ tasks: [TodoTask]) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(tasks)

        var didWriteFile = false
        for url in sharedTasksFileURLs {
            do {
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try data.write(to: url, options: .atomic)
                didWriteFile = true
            } catch {
                logger.error("Failed to write shared tasks file at \(url.path, privacy: .public): \(String(describing: error), privacy: .public)")
            }
        }

        let defaults = UserDefaults(suiteName: AppConfiguration.appGroupIdentifier) ?? .standard
        defaults.set(data, forKey: AppConfiguration.sharedTasksKey)
        defaults.synchronize()
        UserDefaults.standard.set(data, forKey: AppConfiguration.sharedTasksKey)
        UserDefaults.standard.synchronize()
        if !didWriteFile {
            logger.error("Completed task was saved to defaults only; shared files were not writable")
        }
    }

    private static func sharedTasksData() -> Data? {
        for url in sharedTasksFileURLs {
            if let data = try? Data(contentsOf: url) {
                return data
            }
        }

        return UserDefaults(suiteName: AppConfiguration.appGroupIdentifier)?.data(forKey: AppConfiguration.sharedTasksKey) ??
            UserDefaults.standard.data(forKey: AppConfiguration.sharedTasksKey)
    }

    private static var sharedTasksFileURLs: [URL] {
        AppConfiguration.sharedTasksFileURLs
    }
}
