import Foundation
import os

public struct SharedTaskReader {
    private static let logger = Logger(subsystem: "com.example.TodoCalendar", category: "SharedTaskReader")
    private let defaults: UserDefaults

    public init(defaults: UserDefaults? = nil) {
        self.defaults = defaults ??
            UserDefaults(suiteName: AppConfiguration.appGroupIdentifier) ??
            .standard
    }

    public func loadUpcomingTasks(limit: Int = 5) -> [TodoTask] {
        loadUpcomingTaskResult(limit: limit).tasks
    }

    public func loadUpcomingTaskResult(limit: Int = 5) -> SharedTaskReadResult {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        guard let payload = sharedTasksData() else {
            Self.logger.error("No shared task data found")
            return SharedTaskReadResult(tasks: [], status: "未读到共享数据")
        }

        do {
            let tasks = try decoder.decode([TodoTask].self, from: payload.data)
            let upcoming = Array(
                tasks
                    .filter { !$0.isCompleted }
                    .sorted {
                        if $0.hasExplicitTime != $1.hasExplicitTime {
                            return $0.hasExplicitTime && !$1.hasExplicitTime
                        }
                        if $0.startsAt == $1.startsAt {
                            return $0.urgency.sortRank < $1.urgency.sortRank
                        }
                        return $0.startsAt < $1.startsAt
                    }
                    .prefix(limit)
            )
            Self.logger.info("Loaded \(tasks.count, privacy: .public) shared tasks, \(upcoming.count, privacy: .public) upcoming from \(payload.source, privacy: .public)")
            return SharedTaskReadResult(tasks: upcoming, status: "\(payload.source) \(tasks.count)")
        } catch {
            Self.logger.error("Failed to decode shared tasks: \(String(describing: error), privacy: .public)")
            return SharedTaskReadResult(tasks: [], status: "解码失败")
        }
    }

    private func sharedTasksData() -> SharedTaskPayload? {
        dataFromSharedTasksFiles() ??
            defaults.data(forKey: AppConfiguration.sharedTasksKey).map { SharedTaskPayload(data: $0, source: "defaults") }
    }

    private func dataFromSharedTasksFiles() -> SharedTaskPayload? {
        for (source, url) in Self.sharedTasksFileURLs {
            do {
                let data = try Data(contentsOf: url)
                Self.logger.info("Loaded shared tasks file at \(url.path, privacy: .public), bytes \(data.count, privacy: .public)")
                return SharedTaskPayload(data: data, source: source)
            } catch {
                Self.logger.error("Failed to read shared tasks file at \(url.path, privacy: .public): \(String(describing: error), privacy: .public)")
            }
        }
        return nil
    }

    private static var sharedTasksFileURLs: [(String, URL)] {
        AppConfiguration.sharedTasksFileURLs.map { url in
            let source = url == AppConfiguration.localSharedTasksFileURL ? "local" : "appGroup"
            return (source, url)
        }
    }
}

public struct SharedTaskReadResult: Sendable {
    public let tasks: [TodoTask]
    public let status: String

    public init(tasks: [TodoTask], status: String) {
        self.tasks = tasks
        self.status = status
    }
}

private struct SharedTaskPayload {
    let data: Data
    let source: String
}
