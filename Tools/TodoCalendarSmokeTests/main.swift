import Foundation
import TodoCalendarCore

func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fatalError(message)
    }
}

let undo = TaskSpeechParser.parse("撤销")
expect(undo.action == .undo, "Expected undo command")

let spoken = TaskSpeechParser.parse("明天 9 点紧急在上海虹桥站接人")
expect(spoken.action == .create, "Expected create command")
expect(spoken.urgency == .high, "Expected high urgency")
expect(spoken.locationHint == "上海虹桥站", "Expected location hint")
expect(spoken.title.contains("接人"), "Expected task title")

let chineseTime = TaskSpeechParser.parse("明天下午三点半去星巴克见张三")
expect(chineseTime.locationHint == "星巴克", "Expected Chinese-time location hint")
expect(chineseTime.title.contains("见张三"), "Expected Chinese-time task title")
let hour = Calendar.current.component(.hour, from: chineseTime.startsAt)
let minute = Calendar.current.component(.minute, from: chineseTime.startsAt)
expect(hour == 15 && minute == 30, "Expected 15:30")

let campusExam = TaskSpeechParser.parse("B楼考六级")
expect(campusExam.locationHint == "B楼", "Expected campus building location")
expect(campusExam.title == "考六级", "Expected exam task title")
expect(!TaskSpeechParser.shouldAutoResolveLocation("B楼"), "Expected indoor building to skip map lookup")

let campusExamWithMarker = TaskSpeechParser.parse("在B楼考六级")
expect(campusExamWithMarker.locationHint == "B楼", "Expected marker campus building location")
expect(campusExamWithMarker.title == "考六级", "Expected marker exam task title")

let roomExam = TaskSpeechParser.parse("B五零一 6月13号考六级")
expect(roomExam.locationHint == "B501", "Expected spoken room number to become B501")
expect(roomExam.title == "考六级", "Expected room exam title")
expect(!TaskSpeechParser.shouldAutoResolveLocation("B501"), "Expected room number to skip automatic map lookup")
expect(Calendar.current.component(.month, from: roomExam.startsAt) == 6, "Expected June")
expect(Calendar.current.component(.day, from: roomExam.startsAt) == 13, "Expected 13th")

let compactRoomExam = TaskSpeechParser.parse("B307六级")
expect(compactRoomExam.locationHint == "B307", "Expected compact room number location")
expect(compactRoomExam.title == "六级", "Expected compact room title")

let spokenCompactRoomExam = TaskSpeechParser.parse("b三零七六级")
expect(spokenCompactRoomExam.locationHint == "B307", "Expected spoken compact room location")
expect(spokenCompactRoomExam.title == "六级", "Expected spoken compact room title")

let libraryReturn = TaskSpeechParser.parse("明天去图书馆还书")
expect(libraryReturn.locationHint == "图书馆", "Expected library location")
expect(libraryReturn.title == "还书", "Expected return-books title")

let cafeteriaDinner = TaskSpeechParser.parse("晚上去食堂吃饭")
expect(cafeteriaDinner.locationHint == "食堂", "Expected cafeteria location")
expect(cafeteriaDinner.title == "吃饭", "Expected meal title")

let universityExam = TaskSpeechParser.parse("去西安电子科技大学考试")
expect(universityExam.locationHint == "西安电子科技大学", "Expected university location")
expect(universityExam.title == "考试", "Expected university exam title")

let leadingUniversityExam = TaskSpeechParser.parse("西安电子科技大学考试")
expect(leadingUniversityExam.locationHint == "西安电子科技大学", "Expected leading university location")
expect(leadingUniversityExam.title == "考试", "Expected leading university exam title")

let studyRange = TaskSpeechParser.parse("明天9点到11点在图书馆复习")
expect(studyRange.locationHint == "图书馆", "Expected range location")
expect(studyRange.title == "复习", "Expected cleaned range title")
expect(studyRange.endsAt != nil, "Expected end time")
expect(Calendar.current.component(.hour, from: studyRange.startsAt) == 9, "Expected range start hour")
expect(Calendar.current.component(.hour, from: studyRange.endsAt!) == 11, "Expected range end hour")

let dateRangeExam = TaskSpeechParser.parse("7月5到7月8教师资格证")
expect(dateRangeExam.locationHint == nil, "Expected date range not to become location")
expect(dateRangeExam.title == "教师资格证", "Expected date range title")
expect(dateRangeExam.endsAt != nil, "Expected date range end")
expect(Calendar.current.component(.month, from: dateRangeExam.startsAt) == 7, "Expected July start")
expect(Calendar.current.component(.day, from: dateRangeExam.startsAt) == 5, "Expected start day 5")
expect(Calendar.current.component(.day, from: dateRangeExam.endsAt!) == 8, "Expected end day 8")

let defaults = UserDefaults(suiteName: "TodoCalendarSmokeTests.\(UUID().uuidString)")!
let store = await MainActor.run { TaskStore(defaults: defaults) }
await MainActor.run {
    let task = TodoTask(title: "测试事项", startsAt: Date())
    store.add(task)
    expect(store.upcomingTasks.count == 1, "Expected one task")
    store.toggleCompletion(task)
    expect(store.completedTasksPastWeek.count == 1, "Expected one completed task")
    store.toggleCompletion(store.completedTasksPastWeek[0])
    expect(store.upcomingTasks.count == 1, "Expected restored task")
    expect(store.undoLastChange(), "Expected undo to succeed")
    let importedCount = store.importTasks([
        TodoTask(title: "明天9点到11点在图书馆复习", startsAt: Date())
    ])
    expect(importedCount == 1, "Expected imported parsed task")
    let imported = store.upcomingTasks.first { $0.title == "复习" }
    expect(imported?.location?.name == "图书馆", "Expected imported location")
    expect(imported?.endsAt != nil, "Expected imported end time")
    let noTimeCount = store.importTasks([
        TodoTask(title: "拿药", startsAt: Date(), hasExplicitTime: false)
    ])
    expect(noTimeCount == 1, "Expected no-time import")
    let noTime = store.upcomingTasks.first { $0.title == "拿药" }
    expect(noTime?.displayTime == "未设置时间", "Expected no-time display")
    let calendarImportCount = store.importTasks([
        TodoTask(
            title: "日历导入测试",
            startsAt: Date(),
            calendarEventIdentifier: "calendar-import-test",
            calendarLinkSource: .imported,
            source: .calendarImport
        )
    ])
    expect(calendarImportCount == 1, "Expected calendar import source task")
    expect(store.importedTasks.contains { $0.title == "日历导入测试" }, "Expected imported task category")
    expect(store.calendarImportedTasks.count == 1, "Expected one calendar import")
    expect(store.deleteImportedTasks(source: .calendarImport) == 1, "Expected calendar import cleanup")
    expect(!store.importedTasks.contains { $0.title == "日历导入测试" }, "Expected calendar import removed")
    let manualImportedLater = TodoTask(
        title: "教师资格证",
        startsAt: Date(),
        endsAt: Date().addingTimeInterval(2 * 24 * 60 * 60),
        source: .manual
    )
    store.add(manualImportedLater)
    let reminderFixCount = store.importTasks([
        TodoTask(
            title: "教师资格证",
            startsAt: manualImportedLater.startsAt,
            endsAt: manualImportedLater.endsAt,
            source: .reminderImport
        )
    ])
    expect(reminderFixCount == 1, "Expected existing source repair")
    expect(store.upcomingTasks.first { $0.title == "教师资格证" }?.source == .reminderImport, "Expected source changed to reminder import")
}

print("Smoke checks passed")
