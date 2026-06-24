import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

@MainActor
public final class TaskStore: ObservableObject {
    @Published public private(set) var tasks: [TodoTask] = []

    private let defaults: UserDefaults
    private let usesSharedFiles: Bool
    private var undoSnapshots: [[TodoTask]] = []
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private var lastSharedData: Data?
    private var deletedTaskIDs: Set<TodoTask.ID> = []

    public init(defaults: UserDefaults? = nil) {
        usesSharedFiles = defaults == nil
        self.defaults = defaults ??
            UserDefaults(suiteName: AppConfiguration.appGroupIdentifier) ??
            .standard
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
        load()
    }

    public var upcomingTasks: [TodoTask] {
        tasks
            .filter { !$0.isCompleted }
            .sorted {
                if $0.startsAt == $1.startsAt {
                    return $0.urgency.sortRank < $1.urgency.sortRank
                }
                return $0.startsAt < $1.startsAt
            }
    }

    public var upcomingTaskCount: Int {
        tasks.reduce(0) { $0 + ($1.isCompleted ? 0 : 1) }
    }

    public var completedTasksPastWeek: [TodoTask] {
        let cutoff = Date().addingTimeInterval(-7 * 24 * 60 * 60)
        return tasks
            .filter { task in
                guard task.isCompleted else { return false }
                return (task.completedAt ?? task.updatedAt) >= cutoff
            }
            .sorted {
                ($0.completedAt ?? $0.updatedAt) > ($1.completedAt ?? $1.updatedAt)
            }
    }

    public var calendarTasks: [TodoTask] {
        tasks
            .filter { $0.calendarEventIdentifier != nil }
            .sorted {
                if $0.startsAt == $1.startsAt {
                    return $0.urgency.sortRank < $1.urgency.sortRank
                }
                return $0.startsAt < $1.startsAt
            }
    }

    public var calendarTaskCount: Int {
        tasks.reduce(0) { $0 + ($1.calendarEventIdentifier == nil ? 0 : 1) }
    }

    public var importedTasks: [TodoTask] {
        tasks
            .filter { $0.source == .calendarImport || $0.source == .reminderImport }
            .sorted {
                if $0.startsAt == $1.startsAt {
                    return $0.urgency.sortRank < $1.urgency.sortRank
                }
                return $0.startsAt < $1.startsAt
            }
    }

    public var importedTaskCount: Int {
        tasks.reduce(0) { total, task in
            total + (task.source == .calendarImport || task.source == .reminderImport ? 1 : 0)
        }
    }

    public var calendarImportedTaskCount: Int {
        tasks.reduce(0) { $0 + ($1.source == .calendarImport ? 1 : 0) }
    }

    public var reminderImportedTaskCount: Int {
        tasks.reduce(0) { $0 + ($1.source == .reminderImport ? 1 : 0) }
    }

    public var calendarImportedTasks: [TodoTask] {
        importedTasks.filter { $0.source == .calendarImport }
    }

    public var reminderImportedTasks: [TodoTask] {
        importedTasks.filter { $0.source == .reminderImport }
    }

    public func add(_ task: TodoTask) {
        pushUndoSnapshot()
        tasks.append(task)
        save()
    }

    public func attachReminderIdentifier(_ identifier: String, to taskID: TodoTask.ID) {
        guard let index = tasks.firstIndex(where: { $0.id == taskID }),
              tasks[index].reminderIdentifier != identifier else {
            return
        }
        tasks[index].reminderIdentifier = identifier
        tasks[index].updatedAt = Date()
        save()
    }

    @discardableResult
    public func importTasks(_ newTasks: [TodoTask]) -> Int {
        let normalizedTasks = newTasks.map(Self.normalizedImportedTask)
        var tasksToAppend: [TodoTask] = []
        var updatedExistingCount = 0

        for newTask in normalizedTasks {
            if let matchIndex = matchingTaskIndex(for: newTask) {
                if shouldReplaceExistingTask(tasks[matchIndex], with: newTask) {
                    if updatedExistingCount == 0 && tasksToAppend.isEmpty {
                        pushUndoSnapshot()
                    }
                    var updated = newTask
                    updated.createdAt = tasks[matchIndex].createdAt
                    tasks[matchIndex] = updated
                    updatedExistingCount += 1
                } else if tasks[matchIndex].source != newTask.source,
                          newTask.source == .calendarImport || newTask.source == .reminderImport {
                    if updatedExistingCount == 0 && tasksToAppend.isEmpty {
                        pushUndoSnapshot()
                    }
                    tasks[matchIndex].source = newTask.source
                    if tasks[matchIndex].calendarLinkSource == nil {
                        tasks[matchIndex].calendarLinkSource = newTask.calendarLinkSource
                    }
                    if tasks[matchIndex].calendarEventIdentifier == nil {
                        tasks[matchIndex].calendarEventIdentifier = newTask.calendarEventIdentifier
                    }
                    if tasks[matchIndex].reminderIdentifier == nil {
                        tasks[matchIndex].reminderIdentifier = newTask.reminderIdentifier
                    }
                    tasks[matchIndex].updatedAt = Date()
                    updatedExistingCount += 1
                }
                continue
            }

            tasksToAppend.append(newTask)
        }

        guard !tasksToAppend.isEmpty || updatedExistingCount > 0 else { return 0 }
        if updatedExistingCount == 0 {
            pushUndoSnapshot()
        }
        tasks.append(contentsOf: tasksToAppend)
        save()
        return tasksToAppend.count + updatedExistingCount
    }

    private func matchingTaskIndex(for newTask: TodoTask) -> Int? {
        if let index = tasks.firstIndex(where: { $0.id == newTask.id }) {
            return index
        }

        if let identifier = newTask.calendarEventIdentifier,
           let index = tasks.firstIndex(where: { $0.calendarEventIdentifier == identifier }) {
            return index
        }

        if let identifier = newTask.reminderIdentifier,
           let index = tasks.firstIndex(where: { $0.reminderIdentifier == identifier }) {
            return index
        }

        return tasks.firstIndex { existing in
            existing.title == newTask.title &&
                abs(existing.startsAt.timeIntervalSince(newTask.startsAt)) < 60 &&
                existing.displayLocation == newTask.displayLocation
        } ?? tasks.firstIndex { existing in
            guard newTask.source == .calendarImport || newTask.source == .reminderImport else {
                return false
            }
            return existing.title == newTask.title &&
                Calendar.current.isDate(existing.startsAt, inSameDayAs: newTask.startsAt)
        }
    }

    private func shouldReplaceExistingTask(_ existing: TodoTask, with newTask: TodoTask) -> Bool {
        existing.id == newTask.id ||
            (existing.reminderIdentifier != nil && existing.reminderIdentifier == newTask.reminderIdentifier)
    }

    private static func normalizedImportedTask(_ task: TodoTask) -> TodoTask {
        guard task.calendarEventIdentifier == nil else {
            return task
        }

        let parsed = TaskSpeechParser.parse(task.title, now: task.startsAt)
        guard parsed.action == .create,
              parsed.hasExplicitDate || parsed.locationHint != nil || parsed.endsAt != nil else {
            return task
        }

        var updated = task
        updated.title = parsed.title.isEmpty ? task.title : parsed.title
        updated.urgency = parsed.urgency
        updated.startsAt = parsed.startsAt
        updated.endsAt = parsed.endsAt
        updated.hasExplicitTime = parsed.hasExplicitDate
        if let locationHint = parsed.locationHint, !locationHint.isEmpty, task.location == nil {
            updated.location = TaskLocation(name: locationHint)
        }
        return updated
    }

    public func update(_ task: TodoTask) {
        guard let index = tasks.firstIndex(where: { $0.id == task.id }) else { return }
        pushUndoSnapshot()
        var updated = task
        updated.updatedAt = Date()
        tasks[index] = updated
        save()
    }

    public func delete(_ task: TodoTask) {
        pushUndoSnapshot()
        deletedTaskIDs.insert(task.id)
        tasks.removeAll { $0.id == task.id }
        save()
    }

    public func applySyncedDeletedTaskIDs(_ ids: Set<TodoTask.ID>) -> Int {
        let idsToDelete = ids.subtracting(deletedTaskIDs)
        let existingIDs = Set(tasks.map(\.id))
        let matchingIDs = idsToDelete.intersection(existingIDs)
        guard !matchingIDs.isEmpty else {
            deletedTaskIDs.formUnion(ids)
            return 0
        }

        pushUndoSnapshot()
        deletedTaskIDs.formUnion(ids)
        tasks.removeAll { matchingIDs.contains($0.id) }
        save()
        return matchingIDs.count
    }

    public func deleteImportedTasks(source: TaskSource) -> Int {
        let ids = Set(tasks.filter { $0.source == source }.map(\.id))
        guard !ids.isEmpty else { return 0 }
        pushUndoSnapshot()
        deletedTaskIDs.formUnion(ids)
        tasks.removeAll { ids.contains($0.id) }
        save()
        return ids.count
    }

    public func toggleCompletion(_ task: TodoTask) {
        guard let index = tasks.firstIndex(where: { $0.id == task.id }) else { return }
        pushUndoSnapshot()
        tasks[index].isCompleted.toggle()
        tasks[index].completedAt = tasks[index].isCompleted ? Date() : nil
        tasks[index].updatedAt = Date()
        save()
    }

    @discardableResult
    public func undoLastChange() -> Bool {
        guard let snapshot = undoSnapshots.popLast() else { return false }
        tasks = snapshot
        save(recordUndo: false)
        return true
    }

    public func load() {
        guard let data = sharedTasksData(),
              let decoded = try? decoder.decode([TodoTask].self, from: data) else {
            tasks = []
            lastSharedData = nil
            return
        }
        lastSharedData = data
        tasks = decoded.map(Self.repairedTask)
        if tasks != decoded {
            save(recordUndo: false)
        }
    }

    public func reloadFromSharedStorageIfChanged() {
        guard let data = sharedTasksData(),
              data != lastSharedData,
              let decoded = try? decoder.decode([TodoTask].self, from: data) else {
            return
        }

        lastSharedData = data
        tasks = decoded.map(Self.repairedTask)
        if tasks != decoded {
            save(recordUndo: false)
        }
    }

    private static func repairedTask(_ task: TodoTask) -> TodoTask {
        var task = task
        if task.calendarLinkSource == .imported, task.source == .manual {
            task.source = .calendarImport
        }

        let dateLikeLocation = task.location?.name.range(
            of: #"^[0-9零一二两三四五六七八九十]{1,3}\s*月\s*[0-9零一二两三四五六七八九十]{1,3}$"#,
            options: .regularExpression
        ) != nil

        guard dateLikeLocation || !task.hasExplicitTime else {
            return task
        }

        let parsed = TaskSpeechParser.parse(task.title, now: task.startsAt)
        guard parsed.endsAt != nil || parsed.hasExplicitDate else {
            return task
        }

        var repaired = task
        if parsed.title != task.title, !parsed.title.isEmpty {
            repaired.title = parsed.title
        }
        repaired.startsAt = parsed.startsAt
        repaired.endsAt = parsed.endsAt
        repaired.hasExplicitTime = parsed.hasExplicitDate
        if dateLikeLocation {
            repaired.location = parsed.locationHint.map { TaskLocation(name: $0) }
        }
        return repaired
    }

    public func save(recordUndo: Bool = false) {
        if recordUndo { pushUndoSnapshot() }
        guard let data = try? encoder.encode(tasks) else { return }
        lastSharedData = data
        defaults.set(data, forKey: AppConfiguration.sharedTasksKey)
        defaults.synchronize()
        writeSharedTasksFile(data)
#if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
#endif
    }

    private func sharedTasksData() -> Data? {
        if usesSharedFiles {
            dataFromSharedTasksFiles() ?? defaults.data(forKey: AppConfiguration.sharedTasksKey)
        } else {
            defaults.data(forKey: AppConfiguration.sharedTasksKey)
        }
    }

    private func dataFromSharedTasksFiles() -> Data? {
        Self.sharedTasksFileURLs.lazy.compactMap { try? Data(contentsOf: $0) }.first
    }

    private func writeSharedTasksFile(_ data: Data) {
        guard usesSharedFiles else { return }
        var didWrite = false
        for url in Self.sharedTasksFileURLs {
            do {
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try data.write(to: url, options: .atomic)
                didWrite = true
            } catch {
                continue
            }
        }
        if !didWrite { defaults.set(data, forKey: AppConfiguration.sharedTasksKey) }
    }

    private static var sharedTasksFileURLs: [URL] {
        AppConfiguration.sharedTasksFileURLs
    }

    private func pushUndoSnapshot() {
        undoSnapshots.append(tasks)
        if undoSnapshots.count > AppConfiguration.undoHistoryLimit {
            undoSnapshots.removeFirst()
        }
    }
}
