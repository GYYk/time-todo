import Foundation
import TodoCalendarCore

enum ReminderImportServiceError: LocalizedError {
    case unsupportedPlatform
    case automationDenied
    case scriptFailed(String)

    var errorDescription: String? {
        switch self {
        case .unsupportedPlatform:
            "当前平台不支持导入提醒事项"
        case .automationDenied:
            "没有控制提醒事项 App 的权限"
        case .scriptFailed(let message):
            message.isEmpty ? "提醒事项导入失败" : message
        }
    }
}

enum ReminderImportService {
    static func importIncompleteReminders() async throws -> [TodoTask] {
        #if os(macOS)
        try await Task.detached(priority: .userInitiated) {
            try runAppleScriptImport()
        }.value
        #else
        throw ReminderImportServiceError.unsupportedPlatform
        #endif
    }

    #if os(macOS)
    private static func runAppleScriptImport() throws -> [TodoTask] {
        let script = """
        on cleanText(valueText)
            if valueText is missing value then return ""
            set oldDelimiters to AppleScript's text item delimiters
            set AppleScript's text item delimiters to tab
            set parts to text items of (valueText as text)
            set AppleScript's text item delimiters to " "
            set cleaned to parts as text
            set AppleScript's text item delimiters to linefeed
            set parts to text items of cleaned
            set AppleScript's text item delimiters to " "
            set cleaned to parts as text
            set AppleScript's text item delimiters to return
            set parts to text items of cleaned
            set AppleScript's text item delimiters to " "
            set cleaned to parts as text
            set AppleScript's text item delimiters to oldDelimiters
            return cleaned
        end cleanText

        set outputText to ""
        tell application "Reminders"
            repeat with reminderList in lists
                repeat with itemReminder in (reminders of reminderList whose completed is false)
                    set titleText to my cleanText(name of itemReminder)
                    set noteText to my cleanText(body of itemReminder)
                    set dueYear to ""
                    set dueMonth to ""
                    set dueDay to ""
                    set dueHour to ""
                    set dueMinute to ""
                    set dueValue to due date of itemReminder
                    if dueValue is not missing value then
                        set dueYear to year of dueValue as integer
                        set dueMonth to month of dueValue as integer
                        set dueDay to day of dueValue as integer
                        set dueHour to hours of dueValue as integer
                        set dueMinute to minutes of dueValue as integer
                    end if
                    set outputText to outputText & titleText & tab & noteText & tab & dueYear & tab & dueMonth & tab & dueDay & tab & dueHour & tab & dueMinute & linefeed
                end repeat
            end repeat
        end tell
        return outputText
        """

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]

        let outputPipe = Pipe()
        let errorPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = errorPipe

        try process.run()
        process.waitUntilExit()

        let output = String(data: outputPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let errorOutput = String(data: errorPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""

        guard process.terminationStatus == 0 else {
            if errorOutput.localizedCaseInsensitiveContains("not authorized") ||
                errorOutput.localizedCaseInsensitiveContains("没有权限") ||
                errorOutput.localizedCaseInsensitiveContains("not allowed") {
                throw ReminderImportServiceError.automationDenied
            }
            throw ReminderImportServiceError.scriptFailed(errorOutput)
        }

        return parseReminderRows(output)
    }

    private static func parseReminderRows(_ output: String) -> [TodoTask] {
        output
            .split(separator: "\n")
            .compactMap { row -> TodoTask? in
                let columns = row.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
                guard columns.count >= 7 else { return nil }

                let title = columns[0].trimmingCharacters(in: .whitespacesAndNewlines)
                guard !title.isEmpty else { return nil }

                let notes = columns[1].trimmingCharacters(in: .whitespacesAndNewlines)
                let parsedDueDate = makeDate(
                    year: columns[2],
                    month: columns[3],
                    day: columns[4],
                    hour: columns[5],
                    minute: columns[6]
                )
                let dueDate = parsedDueDate ?? Date().addingTimeInterval(60 * 60)

                return TodoTask(
                    title: title,
                    notes: notes,
                    urgency: .normal,
                    startsAt: dueDate,
                    hasExplicitTime: parsedDueDate != nil,
                    location: nil,
                    source: .reminderImport
                )
            }
    }

    private static func makeDate(year: String, month: String, day: String, hour: String, minute: String) -> Date? {
        guard let year = Int(year),
              let month = Int(month),
              let day = Int(day) else {
            return nil
        }

        var components = DateComponents()
        components.calendar = Calendar.current
        components.year = year
        components.month = month
        components.day = day
        components.hour = Int(hour) ?? 9
        components.minute = Int(minute) ?? 0
        return components.date
    }
    #endif
}
