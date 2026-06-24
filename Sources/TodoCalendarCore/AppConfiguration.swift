import Foundation
#if os(macOS)
import Darwin
#endif

public enum AppConfiguration {
    public static let appGroupIdentifier = "group.com.example.TodoCalendar"
    public static let sharedTasksKey = "shared.todo.tasks"
    public static let cloudTasksKey = "cloud.todo.tasks.v1"
    public static let cloudDeletedTaskIDsKey = "cloud.deleted.todo.tasks.v1"
    public static let sharedTasksFileName = "shared-todo-tasks.json"
    public static let localSharedDirectoryName = "时间待办"
    public static let undoHistoryLimit = 12

    public static var appGroupSharedTasksFileURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier)?
            .appendingPathComponent(sharedTasksFileName, isDirectory: false)
    }

    public static var localSharedTasksFileURL: URL? {
        #if os(macOS)
        guard let libraryURL = realUserHomeDirectory?.appendingPathComponent("Library", isDirectory: true) else {
            return nil
        }
        #else
        guard let libraryURL = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first else {
            return nil
        }
        #endif
        return libraryURL
            .appendingPathComponent("Application Support", isDirectory: true)
            .appendingPathComponent(localSharedDirectoryName, isDirectory: true)
            .appendingPathComponent(sharedTasksFileName, isDirectory: false)
    }

    public static var sharedTasksFileURLs: [URL] {
        #if os(macOS)
        [
            localSharedTasksFileURL,
            appGroupSharedTasksFileURL
        ].compactMap(\.self)
        #else
        [
            appGroupSharedTasksFileURL,
            localSharedTasksFileURL
        ].compactMap(\.self)
        #endif
    }

    #if os(macOS)
    private static var realUserHomeDirectory: URL? {
        guard let passwordEntry = getpwuid(getuid()),
              let homeDirectory = passwordEntry.pointee.pw_dir else {
            return nil
        }
        return URL(fileURLWithPath: String(cString: homeDirectory), isDirectory: true)
    }
    #endif
}
