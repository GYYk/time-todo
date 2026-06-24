import AppIntents
import SwiftUI
import TodoCalendarCore
import WidgetKit

struct CompleteTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "完成事项"
    static let description = IntentDescription("把小组件里的待办事项标记为已完成。")
    static let openAppWhenRun = false

    @Parameter(title: "事项 ID")
    var taskID: String

    init() {
        taskID = ""
    }

    init(taskID: UUID) {
        self.taskID = taskID.uuidString
    }

    func perform() async throws -> some IntentResult {
        _ = try SharedTaskWriter.completeTask(idString: taskID)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct UpcomingTasksEntry: TimelineEntry {
    let date: Date
    let tasks: [TodoTask]
    let status: String
}

struct UpcomingTasksProvider: TimelineProvider {
    func placeholder(in context: Context) -> UpcomingTasksEntry {
        UpcomingTasksEntry(
            date: Date(),
            tasks: [
                TodoTask(
                    title: "教师资格证",
                    urgency: .normal,
                    startsAt: Date().addingTimeInterval(3600),
                    endsAt: Date().addingTimeInterval(3 * 3600),
                    location: TaskLocation(name: "图书馆"),
                    source: .reminderImport
                ),
                TodoTask(
                    title: "拿药",
                    urgency: .high,
                    startsAt: Date().addingTimeInterval(7200),
                    hasExplicitTime: false,
                    source: .manual
                )
            ],
            status: "placeholder"
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (UpcomingTasksEntry) -> Void) {
        let result = SharedTaskReader().loadUpcomingTaskResult(limit: 6)
        completion(UpcomingTasksEntry(date: Date(), tasks: result.tasks, status: result.status))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<UpcomingTasksEntry>) -> Void) {
        let result = SharedTaskReader().loadUpcomingTaskResult(limit: 6)
        let entry = UpcomingTasksEntry(date: Date(), tasks: result.tasks, status: result.status)
        let refresh = Calendar.current.date(byAdding: .minute, value: 3, to: Date()) ?? Date().addingTimeInterval(180)
        completion(Timeline(entries: [entry], policy: .after(refresh)))
    }
}

struct UpcomingTasksWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: UpcomingTasksEntry
    private var liveResult: SharedTaskReadResult {
        SharedTaskReader().loadUpcomingTaskResult(limit: 6)
    }

    private var visibleTasks: [TodoTask] {
        entry.tasks.isEmpty ? liveResult.tasks : entry.tasks
    }

    private var readStatus: String {
        entry.tasks.isEmpty ? liveResult.status : entry.status
    }

    var body: some View {
        VStack(alignment: .leading, spacing: layout.spacing) {
            header

            if visibleTasks.isEmpty {
                Spacer(minLength: 4)
                emptyState
                Spacer(minLength: 4)
            } else {
                VStack(alignment: .leading, spacing: layout.rowSpacing) {
                    ForEach(visibleTasks.prefix(layout.maxItems), id: \.id) { task in
                        WidgetTaskRow(
                            task: task,
                            compact: layout.isCompactRow,
                            rowHeight: layout.rowHeight,
                            showsCompletionButton: layout.showsCompletionButton
                        )
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.top, layout.topPadding)
        .padding(.horizontal, layout.horizontalPadding)
        .padding(.bottom, layout.bottomPadding)
        .containerBackground(for: .widget) {
            LinearGradient(
                colors: [
                    Color(red: 0.96, green: 0.97, blue: 0.94),
                    Color(red: 0.86, green: 0.92, blue: 0.91)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        .widgetURL(URL(string: "timetodo://open"))
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            Image(systemName: "calendar.badge.clock")
                .font(.system(size: family == .systemSmall ? 13 : 15, weight: .bold))
                .foregroundStyle(WidgetPalette.blue)
                .frame(width: 24, height: 24)
                .background(Color.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 7))

            VStack(alignment: .leading, spacing: 1) {
                Text("时间待办")
                    .font(family == .systemSmall ? .caption.weight(.bold) : .headline.weight(.bold))
                    .foregroundStyle(WidgetPalette.ink)
                if family != .systemSmall {
                    Text(summaryText)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(WidgetPalette.muted)
                }
            }

            Spacer(minLength: 0)

            Text(countText)
                .font(.caption2.weight(.bold))
                .foregroundStyle(WidgetPalette.ink)
                .frame(minWidth: 24, minHeight: 24)
                .background(Color.white.opacity(0.70), in: Capsule())
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "checkmark.seal")
                .font(.title3)
                .foregroundStyle(WidgetPalette.teal)
            Text("暂无待办")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(WidgetPalette.ink)
            Text("今天先轻一点")
                .font(.caption2)
                .foregroundStyle(WidgetPalette.muted)
            if family != .systemSmall {
                Text(readStatus)
                    .font(.caption2)
                    .foregroundStyle(WidgetPalette.muted.opacity(0.75))
            }
        }
    }

    private var summaryText: String {
        let todayCount = visibleTasks.filter { Calendar.current.isDateInToday($0.startsAt) && $0.hasExplicitTime }.count
        return todayCount == 0 ? "最近事项" : "今天 \(todayCount) 个"
    }

    private var countText: String {
        let shownCount = min(visibleTasks.count, layout.maxItems)
        return shownCount == visibleTasks.count ? "\(visibleTasks.count)" : "\(shownCount)/\(visibleTasks.count)"
    }

    private var layout: WidgetLayout {
        switch family {
        case .systemSmall:
            #if os(iOS)
            WidgetLayout(maxItems: 1, topPadding: 10, horizontalPadding: 10, bottomPadding: 10, spacing: 7, rowSpacing: 5, rowHeight: 58, isCompactRow: true, showsCompletionButton: false)
            #else
            WidgetLayout(maxItems: 2, topPadding: 10, horizontalPadding: 10, bottomPadding: 10, spacing: 7, rowSpacing: 5, rowHeight: 42, isCompactRow: true, showsCompletionButton: true)
            #endif
        case .systemMedium:
            #if os(iOS)
            WidgetLayout(maxItems: 2, topPadding: 10, horizontalPadding: 12, bottomPadding: 10, spacing: 7, rowSpacing: 6, rowHeight: 46, isCompactRow: false, showsCompletionButton: true)
            #else
            WidgetLayout(maxItems: 2, topPadding: 10, horizontalPadding: 12, bottomPadding: 10, spacing: 7, rowSpacing: 6, rowHeight: 46, isCompactRow: false, showsCompletionButton: true)
            #endif
        default:
            #if os(iOS)
            WidgetLayout(maxItems: 4, topPadding: 12, horizontalPadding: 12, bottomPadding: 12, spacing: 8, rowSpacing: 7, rowHeight: 50, isCompactRow: false, showsCompletionButton: true)
            #else
            WidgetLayout(maxItems: 5, topPadding: 10, horizontalPadding: 12, bottomPadding: 10, spacing: 7, rowSpacing: 5, rowHeight: 42, isCompactRow: false, showsCompletionButton: true)
            #endif
        }
    }
}

private struct WidgetLayout {
    let maxItems: Int
    let topPadding: CGFloat
    let horizontalPadding: CGFloat
    let bottomPadding: CGFloat
    let spacing: CGFloat
    let rowSpacing: CGFloat
    let rowHeight: CGFloat
    let isCompactRow: Bool
    let showsCompletionButton: Bool
}

struct WidgetTaskRow: View {
    let task: TodoTask
    let compact: Bool
    let rowHeight: CGFloat
    let showsCompletionButton: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            RoundedRectangle(cornerRadius: 2.5)
                .fill(color(for: task.urgency))
                .frame(width: 4)

            VStack(alignment: .leading, spacing: compact ? 2 : 3) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(task.title)
                        .font(.system(size: compact ? 11 : 12, weight: .bold))
                        .foregroundStyle(WidgetPalette.ink)
                        .lineLimit(1)
                    if !compact {
                        sourceBadge
                    }
                    Spacer(minLength: 0)
                }

                HStack(spacing: 5) {
                    Label(task.compactDisplayTime, systemImage: task.hasExplicitTime ? "clock" : "clock.badge.questionmark")
                        .lineLimit(1)
                    if !compact {
                        Label(task.displayLocation, systemImage: "mappin.and.ellipse")
                        .lineLimit(1)
                    }
                }
                .font(.system(size: compact ? 9 : 10, weight: .medium))
                .foregroundStyle(WidgetPalette.muted)
            }
            .padding(.vertical, 1)

            Spacer(minLength: 0)

            if showsCompletionButton {
                Button(intent: CompleteTaskIntent(taskID: task.id)) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: compact ? 17 : 18, weight: .semibold))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(WidgetPalette.teal)
                        .frame(width: compact ? 24 : 26, height: compact ? 30 : 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("完成\(task.title)")
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, compact ? 3 : 4)
        .background(Color.white.opacity(0.64), in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.black.opacity(0.06), lineWidth: 1)
        )
        .frame(height: rowHeight)
        .clipped()
    }

    private var sourceBadge: some View {
        Text(task.source.title)
            .font(.system(size: compact ? 9 : 10, weight: .bold))
            .foregroundStyle(sourceColor)
            .lineLimit(1)
            .padding(.horizontal, compact ? 4 : 5)
            .padding(.vertical, 1)
            .background(sourceColor.opacity(0.12), in: Capsule())
    }

    private var sourceColor: Color {
        switch task.source {
        case .manual: WidgetPalette.muted
        case .calendarImport: WidgetPalette.gold
        case .reminderImport: WidgetPalette.blue
        }
    }

    private func color(for urgency: TaskUrgency) -> Color {
        switch urgency {
        case .low: WidgetPalette.teal
        case .normal: WidgetPalette.blue
        case .high: WidgetPalette.gold
        case .critical: WidgetPalette.red
        }
    }
}

private enum WidgetPalette {
    static let ink = Color(red: 0.10, green: 0.13, blue: 0.13)
    static let muted = Color(red: 0.38, green: 0.44, blue: 0.43)
    static let teal = Color(red: 0.05, green: 0.45, blue: 0.40)
    static let blue = Color(red: 0.18, green: 0.38, blue: 0.72)
    static let gold = Color(red: 0.77, green: 0.51, blue: 0.15)
    static let red = Color(red: 0.79, green: 0.16, blue: 0.16)
}

struct UpcomingTasksWidget: Widget {
    let kind = "UpcomingTasksWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: UpcomingTasksProvider()) { entry in
            UpcomingTasksWidgetView(entry: entry)
        }
        .configurationDisplayName("时间待办")
        .description("查看最近待办、时间段、地点、紧急度和来源。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
