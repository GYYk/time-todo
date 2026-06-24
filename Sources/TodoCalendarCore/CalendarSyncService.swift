import EventKit
import Foundation

public enum CalendarSyncError: LocalizedError {
    case accessDenied
    case reminderAccessDenied
    case calendarUnavailable
    case reminderCalendarUnavailable
    case reminderImportFailed

    public var errorDescription: String? {
        switch self {
        case .accessDenied: "没有日历访问权限"
        case .reminderAccessDenied: "没有提醒事项访问权限"
        case .calendarUnavailable: "找不到可写入的默认日历"
        case .reminderCalendarUnavailable: "找不到可写入的提醒事项清单"
        case .reminderImportFailed: "提醒事项导入失败"
        }
    }
}

@MainActor
public final class CalendarSyncService {
    private let eventStore = EKEventStore()
    private let syncedReminderListTitle = "时间待办"
    private let metadataPrefix = "[时间待办同步]"

    public init() {}

    public func requestAccess() async throws -> Bool {
        if #available(iOS 17.0, macOS 14.0, *) {
            return try await eventStore.requestFullAccessToEvents()
        } else {
            return try await withCheckedThrowingContinuation { continuation in
                eventStore.requestAccess(to: .event) { granted, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: granted)
                    }
                }
            }
        }
    }

    public func requestReminderAccess() async throws -> Bool {
        if #available(iOS 17.0, macOS 14.0, *) {
            return try await eventStore.requestFullAccessToReminders()
        } else {
            return try await withCheckedThrowingContinuation { continuation in
                eventStore.requestAccess(to: .reminder) { granted, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: granted)
                    }
                }
            }
        }
    }

    @discardableResult
    public func upsertEvent(for task: TodoTask) throws -> String {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
            throw CalendarSyncError.accessDenied
        }

        let event: EKEvent
        if let identifier = task.calendarEventIdentifier,
           let existing = eventStore.event(withIdentifier: identifier) {
            event = existing
        } else {
            event = EKEvent(eventStore: eventStore)
            guard let calendar = eventStore.defaultCalendarForNewEvents else {
                throw CalendarSyncError.calendarUnavailable
            }
            event.calendar = calendar
        }

        event.title = task.title
        event.notes = task.notes
        event.startDate = task.startsAt
        event.endDate = task.effectiveEndDate
        if let location = task.location, !location.isEmpty {
            event.location = [location.name, location.address]
                .filter { !$0.isEmpty }
                .joined(separator: " · ")
        }

        try eventStore.save(event, span: .thisEvent)
        return event.eventIdentifier
    }

    public func deleteEvent(identifier: String) throws {
        guard let event = eventStore.event(withIdentifier: identifier) else { return }
        try eventStore.remove(event, span: .thisEvent)
    }

    @discardableResult
    public func upsertReminder(for task: TodoTask) throws -> String {
        guard Self.hasReminderAccess else {
            throw CalendarSyncError.reminderAccessDenied
        }

        let reminder: EKReminder
        if let identifier = task.reminderIdentifier,
           let existing = eventStore.calendarItem(withIdentifier: identifier) as? EKReminder {
            reminder = existing
        } else {
            reminder = EKReminder(eventStore: eventStore)
            reminder.calendar = try syncedReminderCalendar()
        }

        reminder.title = task.title
        reminder.notes = reminderNotes(for: task)
        reminder.isCompleted = task.isCompleted
        reminder.completionDate = task.isCompleted ? (task.completedAt ?? Date()) : nil
        reminder.dueDateComponents = task.hasExplicitTime ? Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: task.startsAt) : nil
        try eventStore.save(reminder, commit: true)
        return reminder.calendarItemIdentifier
    }

    public func deleteReminder(identifier: String) throws {
        guard let reminder = eventStore.calendarItem(withIdentifier: identifier) as? EKReminder else { return }
        try eventStore.remove(reminder, commit: true)
    }

    public func markReminderDeleted(for task: TodoTask) throws {
        guard Self.hasReminderAccess else {
            throw CalendarSyncError.reminderAccessDenied
        }

        let reminder: EKReminder
        if let identifier = task.reminderIdentifier,
           let existing = eventStore.calendarItem(withIdentifier: identifier) as? EKReminder {
            reminder = existing
        } else {
            reminder = EKReminder(eventStore: eventStore)
            reminder.calendar = try syncedReminderCalendar()
        }

        reminder.title = task.title
        reminder.notes = reminderNotes(for: task, isDeleted: true)
        reminder.isCompleted = true
        reminder.completionDate = Date()
        reminder.dueDateComponents = nil
        try eventStore.save(reminder, commit: true)
    }

    public func importCalendarEvents(
        from startDate: Date,
        to endDate: Date,
        existingCalendarIdentifiers: Set<String>
    ) throws -> [TodoTask] {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
            throw CalendarSyncError.accessDenied
        }

        let importableCalendars = eventStore.calendars(for: .event)
            .filter { calendar in
                calendar.type != .birthday &&
                    !isSystemHolidayCalendar(calendar)
            }

        let predicate = eventStore.predicateForEvents(
            withStart: startDate,
            end: endDate,
            calendars: importableCalendars
        )

        return eventStore.events(matching: predicate)
            .filter { event in
                guard !event.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
                guard event.endDate >= Date().addingTimeInterval(-24 * 60 * 60) else { return false }
                guard !isSystemHolidayEvent(event) else { return false }
                return !existingCalendarIdentifiers.contains(event.eventIdentifier)
            }
            .map { event in
                TodoTask(
                    title: event.title,
                    notes: event.notes ?? "",
                    urgency: .normal,
                    startsAt: event.startDate,
                    endsAt: event.endDate,
                    location: taskLocation(fromEventLocation: event.location),
                    calendarEventIdentifier: event.eventIdentifier,
                    calendarLinkSource: .imported,
                    source: .calendarImport
                )
            }
    }

    private func isSystemHolidayEvent(_ event: EKEvent) -> Bool {
        let calendarTitle = event.calendar.title.lowercased()
        let eventTitle = event.title.lowercased()
        let blockedWords = [
            "节假日", "节日", "假日", "holiday", "holidays",
            "生日", "birthdays", "birthday", "中国节假日", "us holidays"
        ]
        return blockedWords.contains { word in
            calendarTitle.contains(word) || eventTitle.contains(word)
        }
    }

    private func isSystemHolidayCalendar(_ calendar: EKCalendar) -> Bool {
        let title = calendar.title.lowercased()
        let blockedWords = [
            "节假日", "节日", "假日", "holiday", "holidays",
            "生日", "birthdays", "birthday", "中国节假日", "us holidays"
        ]
        return blockedWords.contains { title.contains($0) }
    }

    public func importReminders(existingReminderIdentifiers: Set<String> = []) async throws -> [TodoTask] {
        guard Self.hasReminderAccess else {
            throw CalendarSyncError.reminderAccessDenied
        }

        let predicate = eventStore.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[TodoTask], Error>) in
            eventStore.fetchReminders(matching: predicate) { reminders in
                Task { @MainActor in
                    do {
                        let tasks = try Self.todoTasks(from: reminders ?? [], existingReminderIdentifiers: existingReminderIdentifiers)
                        continuation.resume(returning: tasks)
                    } catch {
                        continuation.resume(throwing: CalendarSyncError.reminderImportFailed)
                    }
                }
            }
        }
    }

    public func importSyncedReminders() async throws -> [TodoTask] {
        try await importSyncedReminderChanges().tasks
    }

    public func importSyncedReminderChanges() async throws -> SyncedReminderChanges {
        guard Self.hasReminderAccess else {
            throw CalendarSyncError.reminderAccessDenied
        }

        let calendars = eventStore.calendars(for: .reminder).filter { $0.title == syncedReminderListTitle }
        let predicate = eventStore.predicateForReminders(in: calendars.isEmpty ? nil : calendars)
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<SyncedReminderChanges, Error>) in
            eventStore.fetchReminders(matching: predicate) { reminders in
                Task { @MainActor in
                    continuation.resume(returning: Self.syncedReminderChanges(from: reminders ?? []))
                }
            }
        }
    }

    private static var hasReminderAccess: Bool {
        let status = EKEventStore.authorizationStatus(for: .reminder)
        if #available(iOS 17.0, macOS 14.0, *) {
            return status == .fullAccess || status == .authorized
        } else {
            return status == .authorized
        }
    }

    private static func todoTasks(from reminders: [EKReminder], existingReminderIdentifiers: Set<String>) throws -> [TodoTask] {
        reminders.compactMap { reminder in
            guard !existingReminderIdentifiers.contains(reminder.calendarItemIdentifier) else { return nil }
            let title = reminder.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { return nil }

            let parsedDueDate: Date?
            if let dueDateComponents = reminder.dueDateComponents,
               let date = Calendar.current.date(from: dueDateComponents) {
                parsedDueDate = date
            } else {
                parsedDueDate = nil
            }
            let dueDate = parsedDueDate ?? Date().addingTimeInterval(60 * 60)
            let metadata = Self.syncedReminderMetadata(reminder.notes ?? "")

            return TodoTask(
                id: metadata?.id ?? UUID(),
                title: title,
                notes: metadata?.notes ?? Self.nonMetadataNotes(from: reminder.notes),
                urgency: metadata?.urgency ?? .normal,
                startsAt: metadata?.startsAt ?? dueDate,
                endsAt: metadata?.endsAt,
                hasExplicitTime: metadata?.hasExplicitTime ?? (parsedDueDate != nil),
                location: metadata?.location,
                reminderIdentifier: reminder.calendarItemIdentifier,
                source: .reminderImport
            )
        }
    }

    private static func todoTasks(fromSyncedReminders reminders: [EKReminder]) -> [TodoTask] {
        syncedReminderChanges(from: reminders).tasks
    }

    private static func syncedReminderChanges(from reminders: [EKReminder]) -> SyncedReminderChanges {
        var tasks: [TodoTask] = []
        var deletedIDs: Set<UUID> = []

        for reminder in reminders {
            guard let metadata = Self.syncedReminderMetadata(reminder.notes ?? "") else { continue }
            if metadata.isDeleted {
                deletedIDs.insert(metadata.id)
                continue
            }

            let title = reminder.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { continue }

            tasks.append(TodoTask(
                id: metadata.id,
                title: title,
                notes: metadata.notes,
                urgency: metadata.urgency,
                startsAt: metadata.startsAt,
                endsAt: metadata.endsAt,
                hasExplicitTime: metadata.hasExplicitTime,
                location: metadata.location,
                isCompleted: reminder.isCompleted,
                completedAt: reminder.completionDate,
                reminderIdentifier: reminder.calendarItemIdentifier,
                source: .manual
            ))
        }

        return SyncedReminderChanges(tasks: tasks, deletedIDs: deletedIDs)
    }

    public static var hasCalendarAccess: Bool {
        let status = EKEventStore.authorizationStatus(for: .event)
        if #available(iOS 17.0, macOS 14.0, *) {
            return status == .fullAccess || status == .authorized
        } else {
            return status == .authorized
        }
    }

    public static var hasRemindersAccess: Bool {
        hasReminderAccess
    }

    public static var reminderAuthorizationStatusDescription: String {
        switch EKEventStore.authorizationStatus(for: .reminder) {
        case .notDetermined: "未询问权限"
        case .restricted: "系统限制访问"
        case .denied: "已拒绝访问"
        case .authorized: "已授权"
        case .fullAccess: "已完全授权"
        case .writeOnly: "仅写入权限"
        @unknown default: "未知权限状态"
        }
    }

    public static var calendarAuthorizationStatusDescription: String {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .notDetermined: "未询问权限"
        case .restricted: "系统限制访问"
        case .denied: "已拒绝访问"
        case .authorized: "已授权"
        case .fullAccess: "已完全授权"
        case .writeOnly: "仅写入权限"
        @unknown default: "未知权限状态"
        }
    }

    public static func reminderImportFallbackMessage() -> String {
        "提醒事项权限：\(reminderAuthorizationStatusDescription)"
    }

    private func syncedReminderCalendar() throws -> EKCalendar {
        if let existing = eventStore.calendars(for: .reminder).first(where: { $0.title == syncedReminderListTitle && $0.allowsContentModifications }) {
            return existing
        }

        let calendar = EKCalendar(for: .reminder, eventStore: eventStore)
        calendar.title = syncedReminderListTitle
        guard let source = eventStore.sources.first(where: { $0.sourceType == .calDAV && $0.title.localizedCaseInsensitiveContains("icloud") }) ??
            eventStore.sources.first(where: { $0.sourceType == .calDAV }) ??
            eventStore.defaultCalendarForNewReminders()?.source ??
            eventStore.sources.first else {
            throw CalendarSyncError.reminderCalendarUnavailable
        }
        calendar.source = source
        try eventStore.saveCalendar(calendar, commit: true)
        return calendar
    }

    private func reminderNotes(for task: TodoTask, isDeleted: Bool = false) -> String {
        var lines = [metadataPrefix]
        lines.append("id=\(task.id.uuidString)")
        if isDeleted {
            lines.append("deleted=true")
        }
        lines.append("urgency=\(task.urgency.rawValue)")
        lines.append("startsAt=\(Self.isoString(from: task.startsAt))")
        if let endsAt = task.endsAt {
            lines.append("endsAt=\(Self.isoString(from: endsAt))")
        }
        lines.append("hasExplicitTime=\(task.hasExplicitTime ? "true" : "false")")
        if let location = task.location, !location.isEmpty {
            lines.append("locationName=\(Self.escaped(location.name))")
            lines.append("locationAddress=\(Self.escaped(location.address))")
            if let latitude = location.latitude {
                lines.append("latitude=\(latitude)")
            }
            if let longitude = location.longitude {
                lines.append("longitude=\(longitude)")
            }
        }
        if !task.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append("notes=\(Self.escaped(task.notes))")
        }
        return lines.joined(separator: "\n")
    }

    private static func syncedReminderMetadata(_ notes: String) -> SyncedReminderMetadata? {
        guard notes.contains("[时间待办同步]") else { return nil }
        var values: [String: String] = [:]
        for line in notes.split(separator: "\n").map(String.init) {
            guard let separator = line.firstIndex(of: "=") else { continue }
            values[String(line[..<separator])] = String(line[line.index(after: separator)...])
        }

        guard let idString = values["id"],
              let id = UUID(uuidString: idString),
              let startsAtString = values["startsAt"],
              let startsAt = isoDate(from: startsAtString) else {
            return nil
        }

        let location: TaskLocation?
        if values["locationName"] != nil || values["locationAddress"] != nil {
            location = TaskLocation(
                name: unescaped(values["locationName"] ?? ""),
                address: unescaped(values["locationAddress"] ?? ""),
                latitude: values["latitude"].flatMap(Double.init),
                longitude: values["longitude"].flatMap(Double.init)
            )
        } else {
            location = nil
        }

        return SyncedReminderMetadata(
            id: id,
            urgency: values["urgency"].flatMap(TaskUrgency.init(rawValue:)) ?? .normal,
            startsAt: startsAt,
            endsAt: values["endsAt"].flatMap(isoDate),
            hasExplicitTime: values["hasExplicitTime"] != "false",
            location: location,
            notes: unescaped(values["notes"] ?? ""),
            isDeleted: values["deleted"] == "true"
        )
    }

    private static func nonMetadataNotes(from notes: String?) -> String {
        guard let notes, !notes.contains("[时间待办同步]") else { return "" }
        return notes
    }

    private static func isoString(from date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }

    private static func isoDate(from string: String) -> Date? {
        ISO8601DateFormatter().date(from: string)
    }

    private static func escaped(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\n", with: "\\n")
    }

    private static func unescaped(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\n", with: "\n")
            .replacingOccurrences(of: "\\\\", with: "\\")
    }

    private func taskLocation(fromEventLocation location: String?) -> TaskLocation? {
        guard let location = location?.trimmingCharacters(in: .whitespacesAndNewlines),
              !location.isEmpty else {
            return nil
        }
        return TaskLocation(name: location)
    }
}

private struct SyncedReminderMetadata {
    let id: UUID
    let urgency: TaskUrgency
    let startsAt: Date
    let endsAt: Date?
    let hasExplicitTime: Bool
    let location: TaskLocation?
    let notes: String
    let isDeleted: Bool
}

public struct SyncedReminderChanges: Sendable {
    public let tasks: [TodoTask]
    public let deletedIDs: Set<UUID>

    public init(tasks: [TodoTask], deletedIDs: Set<UUID>) {
        self.tasks = tasks
        self.deletedIDs = deletedIDs
    }
}
