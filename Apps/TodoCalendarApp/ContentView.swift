import MapKit
import SwiftUI
import TodoCalendarCore

private enum TaskCategory: String, CaseIterable, Identifiable {
    case upcoming
    case calendar
    case imported
    case completed

    var id: String { rawValue }

    var title: String {
        switch self {
        case .upcoming: "待办事项"
        case .calendar: "在日历中"
        case .imported: "导入事项"
        case .completed: "近一周已完成"
        }
    }

    var subtitle: String {
        switch self {
        case .upcoming: "按时间和紧急度整理"
        case .calendar: "已同步到系统日历"
        case .imported: "日历和提醒事项导入"
        case .completed: "可恢复已完成事项"
        }
    }

    var systemImage: String {
        switch self {
        case .upcoming: "checklist"
        case .calendar: "calendar.badge.checkmark"
        case .imported: "tray.and.arrow.down"
        case .completed: "checkmark.circle"
        }
    }

    var emptyTitle: String {
        switch self {
        case .upcoming: "还没有待办事项"
        case .calendar: "还没有加入日历的事项"
        case .imported: "还没有导入事项"
        case .completed: "近一周没有已完成事项"
        }
    }

    var emptySystemImage: String {
        switch self {
        case .upcoming: "calendar.badge.plus"
        case .calendar: "calendar"
        case .imported: "tray"
        case .completed: "checkmark.circle"
        }
    }
}

struct ContentView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @EnvironmentObject private var taskStore: TaskStore
    @AppStorage("showsMenuBarItem") private var showsMenuBarItem = true
    @State private var calendarSync = CalendarSyncService()
    @State private var statusMessage: String?
    @State private var selectedCategory: TaskCategory = .upcoming
    @State private var expandedCategories: Set<TaskCategory> = [.upcoming, .calendar, .imported, .completed]
    @State private var selectedUpcomingIDs: Set<TodoTask.ID> = []
    @State private var selectedCalendarIDs: Set<TodoTask.ID> = []
    @State private var selectedImportedIDs: Set<TodoTask.ID> = []
    @State private var selectedCompletedIDs: Set<TodoTask.ID> = []
    @State private var locationCandidatesByTaskID: [TodoTask.ID: [TaskLocation]] = [:]
    @State private var editingTask: TodoTask?
    @State private var isMobileToolsExpanded = false
    @State private var lastReminderSyncDate = Date.distantPast
    private let sharedRefreshTimer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        content
            .onReceive(sharedRefreshTimer) { _ in
                taskStore.reloadFromSharedStorageIfChanged()
                syncRemindersIfNeeded()
            }
            .sheet(item: $editingTask) { task in
                TaskEditorView(
                    task: task,
                    onCancel: { editingTask = nil },
                    onSave: { updated in
                        saveEditedTask(updated)
                    }
                )
            }
    }

    @ViewBuilder
    private var content: some View {
        if usesCompactLayout {
            mobileContent
        } else {
            desktopContent
        }
    }

    private var desktopContent: some View {
        ZStack {
            AppTheme.workspaceBackground
                .ignoresSafeArea()

            HStack(spacing: 0) {
                sidebar

                Divider()
                    .overlay(AppTheme.panelStroke)

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        header
                        TaskComposerView(onAddTask: syncReminder)
                            .frame(maxWidth: 760)
                        activeSection
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 14)
                    .padding(.bottom, 22)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                .frame(minWidth: 520)

                Divider()
                    .overlay(AppTheme.panelStroke)

                weekRail
            }
            .padding(.top, titleBarClearance)
        }
        .frame(minWidth: 1120, minHeight: 760)
    }

    private var mobileContent: some View {
        ZStack {
            AppTheme.workspaceBackground
                .ignoresSafeArea()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    mobileHeader
                    mobileCategoryTabs
                    TaskComposerView(onAddTask: syncReminder)
                    activeSection
                    mobileToolsSection
                    mobileWeekSection
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)
                .padding(.bottom, 28)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
    }

    private var usesCompactLayout: Bool {
        #if os(iOS)
        horizontalSizeClass == .compact
        #else
        false
        #endif
    }

    private var mobileHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("时间待办")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(AppTheme.ink)
                    Text(selectedCategory.subtitle)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(AppTheme.muted)
                        .lineLimit(1)
                }

                Spacer()

                Text("\(taskStore.upcomingTaskCount)")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(AppTheme.teal)
                    .frame(width: 42, height: 42)
                    .background(Color.white.opacity(0.78), in: Circle())
                    .overlay(Circle().stroke(AppTheme.panelStroke, lineWidth: 1))
                    .accessibilityLabel("待办事项 \(taskStore.upcomingTaskCount) 个")
            }

            HStack(spacing: 8) {
                summaryPill("全部", count: taskStore.tasks.count, color: AppTheme.muted)
                summaryPill("日历", count: taskStore.calendarTaskCount, color: AppTheme.teal)
                summaryPill("导入", count: taskStore.importedTaskCount, color: AppTheme.gold)
            }
        }
    }

    private var mobileCategoryTabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(TaskCategory.allCases) { category in
                    mobileCategoryChip(category)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var mobileToolsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeOut(duration: 0.18)) {
                    isMobileToolsExpanded.toggle()
                }
            } label: {
                HStack {
                    Label("导入和清理", systemImage: "slider.horizontal.3")
                        .font(.subheadline.weight(.bold))
                    Spacer()
                    Image(systemName: isMobileToolsExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.bold))
                }
                .foregroundStyle(AppTheme.ink)
            }
            .buttonStyle(.plain)

            if isMobileToolsExpanded {
                VStack(spacing: 9) {
                    mobileToolButton("导入日历", systemImage: "calendar.badge.arrow.down", action: importCalendarEvents)
                    mobileToolButton("导入提醒事项", systemImage: "checklist", action: importReminders)
                    mobileToolButton("清理事项", systemImage: "line.3.horizontal.decrease.circle", disabled: expiredTasks.isEmpty, action: clearExpiredTasks)

                    HStack(spacing: 9) {
                        mobileToolButton("清理日历", systemImage: "calendar.badge.minus", role: .destructive, disabled: taskStore.calendarImportedTaskCount == 0) {
                            clearImportedTasks(source: .calendarImport)
                        }
                        mobileToolButton("清理提醒", systemImage: "checklist.unchecked", role: .destructive, disabled: taskStore.reminderImportedTaskCount == 0) {
                            clearImportedTasks(source: .reminderImport)
                        }
                    }
                }
                .transition(.opacity)
            }
        }
        .padding(13)
        .panelSurface(cornerRadius: 12)
    }

    private var mobileWeekSection: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Label("一周安排", systemImage: "calendar")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(AppTheme.ink)
                Spacer()
                Text("有时间的事项")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppTheme.muted)
            }

            VStack(spacing: 8) {
                ForEach(weekDays, id: \.start) { day in
                    dayScheduleRow(day)
                }
            }
        }
        .padding(13)
        .panelSurface(cornerRadius: 12)
    }

    private func mobileCategoryChip(_ category: TaskCategory) -> some View {
        Button {
            withAnimation(.easeOut(duration: 0.16)) {
                selectedCategory = category
            }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: category.systemImage)
                    .font(.system(size: 13, weight: .semibold))
                Text(category.title)
                    .font(.caption.weight(.bold))
                Text("\(categoryCount(for: category))")
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Color.white.opacity(0.75), in: Capsule())
            }
            .foregroundStyle(selectedCategory == category ? .white : categoryTint(for: category))
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .background(
                selectedCategory == category ? categoryTint(for: category) : categoryTint(for: category).opacity(0.11),
                in: Capsule()
            )
        }
        .buttonStyle(.plain)
    }

    private func mobileToolButton(
        _ title: String,
        systemImage: String,
        role: ButtonRole? = nil,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(role: role, action: action) {
            Label(title, systemImage: systemImage)
                .font(.caption.weight(.bold))
                .frame(maxWidth: .infinity)
                .frame(minHeight: 36)
        }
        .buttonStyle(.bordered)
        .disabled(disabled)
    }

    private func categoryCount(for category: TaskCategory) -> Int {
        switch category {
        case .upcoming: taskStore.upcomingTaskCount
        case .calendar: taskStore.calendarTaskCount
        case .imported: taskStore.importedTaskCount
        case .completed: taskStore.completedTasksPastWeek.count
        }
    }

    private func categoryTint(for category: TaskCategory) -> Color {
        switch category {
        case .upcoming: AppTheme.blue
        case .calendar: AppTheme.teal
        case .imported: AppTheme.gold
        case .completed: AppTheme.completed
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 7) {
                Text("时间待办")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(AppTheme.ink)
                Text("今天要做什么，一眼看清")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppTheme.muted)
            }
            .padding(.top, 4)

            VStack(spacing: 8) {
                categoryButton(.upcoming, count: taskStore.upcomingTaskCount, tint: AppTheme.blue)
                categoryButton(.calendar, count: taskStore.calendarTaskCount, tint: AppTheme.teal)
                categoryButton(.imported, count: taskStore.importedTaskCount, tint: AppTheme.gold)
                categoryButton(.completed, count: taskStore.completedTasksPastWeek.count, tint: AppTheme.completed)
            }

            Divider()
                .padding(.vertical, 4)

            VStack(alignment: .leading, spacing: 10) {
                Text("紧急度")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(AppTheme.muted)
                urgencyLegend(.critical)
                urgencyLegend(.high)
                urgencyLegend(.normal)
                urgencyLegend(.low)
            }

            Spacer()

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "calendar.badge.clock")
                        .foregroundStyle(AppTheme.blue)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(todayTaskCount)")
                            .font(.title2.bold())
                            .foregroundStyle(AppTheme.ink)
                        Text("今天的事项")
                            .font(.caption)
                            .foregroundStyle(AppTheme.muted)
                    }
                }

                Toggle(isOn: $showsMenuBarItem) {
                    Label("菜单栏图标", systemImage: "menubar.rectangle")
                        .font(.caption.weight(.semibold))
                }
                .toggleStyle(.switch)
                .controlSize(.small)
                .help("控制右上角快速录入图标是否显示")

                Button {
                    importCalendarEvents()
                } label: {
                    Label("导入日历", systemImage: "calendar.badge.arrow.down")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .help("导入系统日历中从昨天到未来一年的日程")

                Button {
                    importReminders()
                } label: {
                    Label("导入提醒事项", systemImage: "checklist")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .help("导入苹果提醒事项中未完成的项目")

                Button {
                    clearExpiredTasks()
                } label: {
                    Label("清理事项", systemImage: "line.3.horizontal.decrease.circle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(AppTheme.teal)
                .disabled(expiredTasks.isEmpty)
                .help("删除所有时间早于当前时间的未完成事项，并同步删除日历事件")

                Button(role: .destructive) {
                    clearImportedTasks(source: .calendarImport)
                } label: {
                    Label("清理日历导入", systemImage: "calendar.badge.minus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(taskStore.calendarImportedTaskCount == 0)

                Button(role: .destructive) {
                    clearImportedTasks(source: .reminderImport)
                } label: {
                    Label("清理提醒导入", systemImage: "checklist.unchecked")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(taskStore.reminderImportedTaskCount == 0)
            }
            .padding(12)
            .background(AppTheme.sidebarTile, in: RoundedRectangle(cornerRadius: 12))
        }
        .padding(18)
        .frame(width: 236, alignment: .topLeading)
        .background(AppTheme.sidebarBackground)
    }

    private var titleBarClearance: CGFloat {
        #if os(macOS)
        8
        #else
        0
        #endif
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(selectedCategory.title)
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundStyle(AppTheme.ink)
                    Text(selectedCategory.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.muted)
                }

                Spacer()

                HStack(spacing: 8) {
                    summaryPill("全部", count: taskStore.tasks.count, color: AppTheme.muted)
                    summaryPill("日历", count: taskStore.calendarTaskCount, color: AppTheme.teal)
                    summaryPill("导入", count: taskStore.importedTaskCount, color: AppTheme.gold)
                }
            }

            if let statusMessage {
                Label(statusMessage, systemImage: "checkmark.seal")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppTheme.muted)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(AppTheme.subtleFill, in: Capsule())
            }
        }
    }

    @ViewBuilder
    private var activeSection: some View {
        switch selectedCategory {
        case .upcoming:
            let tasks = taskStore.upcomingTasks
            taskSection(
                category: .upcoming,
                tasks: tasks,
                selectedIDs: $selectedUpcomingIDs
            ) {
                ForEach(tasks) { task in
                    taskRow(for: task, selectedIDs: $selectedUpcomingIDs)
                }
            }
        case .calendar:
            let tasks = taskStore.calendarTasks
            taskSection(
                category: .calendar,
                tasks: tasks,
                selectedIDs: $selectedCalendarIDs
            ) {
                ForEach(tasks) { task in
                    taskRow(for: task, selectedIDs: $selectedCalendarIDs)
                }
            }
        case .imported:
            let tasks = taskStore.importedTasks
            taskSection(
                category: .imported,
                tasks: tasks,
                selectedIDs: $selectedImportedIDs
            ) {
                ForEach(tasks) { task in
                    taskRow(for: task, selectedIDs: $selectedImportedIDs)
                }
            }
        case .completed:
            let tasks = taskStore.completedTasksPastWeek
            taskSection(
                category: .completed,
                tasks: tasks,
                selectedIDs: $selectedCompletedIDs
            ) {
                ForEach(tasks) { task in
                    taskRow(for: task, selectedIDs: $selectedCompletedIDs)
                }
            }
        }
    }

    private var weekRail: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("一周安排")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(AppTheme.ink)
                    Text("有时间的事项")
                        .font(.caption)
                        .foregroundStyle(AppTheme.muted)
                }
                Spacer()
                Image(systemName: "calendar")
                    .foregroundStyle(AppTheme.blue)
            }

            VStack(spacing: 10) {
                ForEach(weekDays, id: \.start) { day in
                    dayScheduleRow(day)
                }
            }

            Spacer()
        }
        .padding(18)
        .frame(width: 292, alignment: .topLeading)
        .background(AppTheme.railBackground)
    }

    private var expiredTasks: [TodoTask] {
        let now = Date()
        return taskStore.tasks.filter { !$0.isCompleted && $0.startsAt < now }
    }

    private var todayTaskCount: Int {
        let calendar = Calendar.current
        return taskStore.tasks.reduce(0) { count, task in
            count + (!task.isCompleted && calendar.isDateInToday(task.startsAt) ? 1 : 0)
        }
    }

    private var weekDays: [(start: Date, tasks: [TodoTask])] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let upcoming = taskStore.upcomingTasks
        return (0..<7).map { offset in
            let start = calendar.date(byAdding: .day, value: offset, to: today) ?? today
            let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start
            let tasks = upcoming.filter { $0.startsAt >= start && $0.startsAt < end }
            return (start, tasks)
        }
    }

    private func categoryButton(_ category: TaskCategory, count: Int, tint: Color) -> some View {
        Button {
            withAnimation(.easeOut(duration: 0.16)) {
                selectedCategory = category
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: category.systemImage)
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 28, height: 28)
                    .foregroundStyle(selectedCategory == category ? .white : tint)
                    .background(selectedCategory == category ? tint : tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))

                VStack(alignment: .leading, spacing: 2) {
                    Text(category.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.ink)
                    Text(category.subtitle)
                        .font(.caption2)
                        .foregroundStyle(AppTheme.muted)
                        .lineLimit(1)
                }

                Spacer()

                Text("\(count)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(selectedCategory == category ? tint : AppTheme.muted)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(selectedCategory == category ? 0.92 : 0.58), in: Capsule())
            }
            .padding(9)
            .background(selectedCategory == category ? Color.white.opacity(0.92) : Color.clear, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    private func urgencyLegend(_ urgency: TaskUrgency) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(urgency.color)
                .frame(width: 9, height: 9)
            Text(urgency.title)
                .font(.caption.weight(.medium))
                .foregroundStyle(AppTheme.ink)
            Spacer()
        }
    }

    private func summaryPill(_ title: String, count: Int, color: Color) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(title)
            Text("\(count)")
                .fontWeight(.bold)
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(AppTheme.ink)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color.white.opacity(0.78), in: Capsule())
        .overlay(Capsule().stroke(AppTheme.panelStroke, lineWidth: 1))
    }

    private func dayScheduleRow(_ day: (start: Date, tasks: [TodoTask])) -> some View {
        let calendar = Calendar.current
        let isToday = calendar.isDateInToday(day.start)

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(day.start.formatted(.dateTime.weekday(.wide)))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(isToday ? AppTheme.blue : AppTheme.ink)
                    Text(day.start.formatted(.dateTime.month().day()))
                        .font(.caption2)
                        .foregroundStyle(AppTheme.muted)
                }

                Spacer()

                Text("\(day.tasks.count)")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(isToday ? .white : AppTheme.muted)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(isToday ? AppTheme.blue : AppTheme.subtleFill, in: Capsule())
            }

            if day.tasks.isEmpty {
                Text("空闲")
                    .font(.caption2)
                    .foregroundStyle(AppTheme.muted)
                    .padding(.vertical, 2)
            } else {
                VStack(spacing: 6) {
                    ForEach(day.tasks.prefix(3)) { task in
                        HStack(spacing: 7) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(task.urgency.color)
                                .frame(width: 4, height: 26)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(task.title)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AppTheme.ink)
                                    .lineLimit(1)
                                Text(task.compactDisplayTime)
                                    .font(.caption2)
                                    .foregroundStyle(AppTheme.muted)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.68), in: RoundedRectangle(cornerRadius: 8))
                    }

                    if day.tasks.count > 3 {
                        Text("还有 \(day.tasks.count - 3) 个")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(AppTheme.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .padding(11)
        .background(isToday ? AppTheme.blue.opacity(0.10) : Color.white.opacity(0.48), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(isToday ? AppTheme.blue.opacity(0.25) : AppTheme.panelStroke, lineWidth: 1)
        )
    }

    private func taskRow(for task: TodoTask, selectedIDs: Binding<Set<TodoTask.ID>>) -> some View {
        TaskRowView(
            task: task,
            isSelected: selectedIDs.wrappedValue.contains(task.id),
            locationCandidates: locationCandidatesByTaskID[task.id] ?? [],
            onToggleSelection: { toggleSelection(task.id, in: selectedIDs) },
            onToggle: { toggleCompletion(task) },
            onResolveLocation: { resolveLocation(for: task) },
            onSelectLocation: { selectLocation($0, for: task) },
            onToggleCalendar: { toggleCalendar(task) },
            onEdit: { editingTask = task },
            onDelete: { deleteTask(task) }
        )
    }

    private func taskSection<Content: View>(
        category: TaskCategory,
        tasks: [TodoTask],
        selectedIDs: Binding<Set<TodoTask.ID>>,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let visibleIDs = Set(tasks.map(\.id))
        let selectedVisibleIDs = selectedIDs.wrappedValue.intersection(visibleIDs)
        let allSelected = !tasks.isEmpty && selectedVisibleIDs.count == tasks.count
        let isExpanded = expandedCategories.contains(category)

        return VStack(spacing: 0) {
            Group {
                if usesCompactLayout {
                    VStack(alignment: .leading, spacing: 10) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                if isExpanded {
                                    expandedCategories.remove(category)
                                } else {
                                    expandedCategories.insert(category)
                                }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .frame(width: 16)
                                Label(category.title, systemImage: category.systemImage)
                                    .font(.headline.weight(.bold))
                                    .foregroundStyle(AppTheme.ink)
                                Spacer()
                                Text("\(tasks.count)")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AppTheme.muted)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(AppTheme.subtleFill, in: Capsule())
                            }
                        }
                        .contentShape(Rectangle())
                        .buttonStyle(.plain)

                        HStack(spacing: 9) {
                            Button {
                                if allSelected {
                                    selectedIDs.wrappedValue.subtract(visibleIDs)
                                } else {
                                    selectedIDs.wrappedValue.formUnion(visibleIDs)
                                }
                            } label: {
                                Label(allSelected ? "取消全选" : "全选", systemImage: allSelected ? "checkmark.circle.fill" : "checkmark.circle")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(tasks.isEmpty)

                            Button(role: .destructive) {
                                deleteTasks(tasks.filter { selectedIDs.wrappedValue.contains($0.id) })
                                selectedIDs.wrappedValue.subtract(visibleIDs)
                            } label: {
                                Label("删除", systemImage: "trash")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(selectedVisibleIDs.isEmpty)
                        }
                    }
                } else {
                    HStack(spacing: 10) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                if isExpanded {
                                    expandedCategories.remove(category)
                                } else {
                                    expandedCategories.insert(category)
                                }
                            }
                        } label: {
                            Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                                .font(.caption.weight(.bold))
                                .frame(width: 16)
                            Label(category.title, systemImage: category.systemImage)
                                .font(.headline.weight(.bold))
                                .foregroundStyle(AppTheme.ink)
                            Spacer()
                            Text("\(tasks.count)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppTheme.muted)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(AppTheme.subtleFill, in: Capsule())
                        }
                        .contentShape(Rectangle())
                        .buttonStyle(.plain)

                        Button {
                            if allSelected {
                                selectedIDs.wrappedValue.subtract(visibleIDs)
                            } else {
                                selectedIDs.wrappedValue.formUnion(visibleIDs)
                            }
                        } label: {
                            Label(allSelected ? "取消全选" : "全选", systemImage: allSelected ? "checkmark.circle.fill" : "checkmark.circle")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(tasks.isEmpty)

                        Button(role: .destructive) {
                            deleteTasks(tasks.filter { selectedIDs.wrappedValue.contains($0.id) })
                            selectedIDs.wrappedValue.subtract(visibleIDs)
                        } label: {
                            Label("删除", systemImage: "trash")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(selectedVisibleIDs.isEmpty)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            if isExpanded {
                LazyVStack(spacing: 10) {
                    if tasks.isEmpty {
                        ContentUnavailableView(category.emptyTitle, systemImage: category.emptySystemImage)
                            .frame(maxWidth: .infinity, minHeight: usesCompactLayout ? 130 : 190)
                            .foregroundStyle(AppTheme.muted)
                    } else {
                        content()
                    }
                }
                .padding([.horizontal, .bottom], 12)
                .transition(.opacity)
            }
        }
        .panelSurface(cornerRadius: 12)
        .frame(maxWidth: usesCompactLayout ? .infinity : 760)
    }

    private func toggleSelection(_ id: TodoTask.ID, in selectedIDs: Binding<Set<TodoTask.ID>>) {
        if selectedIDs.wrappedValue.contains(id) {
            selectedIDs.wrappedValue.remove(id)
        } else {
            selectedIDs.wrappedValue.insert(id)
        }
    }

    private func toggleCalendar(_ task: TodoTask) {
        Task {
            do {
                if task.calendarLinkSource == .imported {
                    statusMessage = "这是从系统日历导入的事项，不会删除原生日历事件"
                    return
                }

                if let identifier = task.calendarEventIdentifier,
                   task.calendarLinkSource == .appSynced || task.calendarLinkSource == nil {
                    try calendarSync.deleteEvent(identifier: identifier)
                    var updated = task
                    updated.calendarEventIdentifier = nil
                    updated.calendarLinkSource = nil
                    taskStore.update(updated)
                    statusMessage = "已从日历移除"
                    return
                }

                let granted = try await calendarSync.requestAccess()
                guard granted else {
                    statusMessage = "日历权限未开启"
                    return
                }
                let identifier = try calendarSync.upsertEvent(for: task)
                var updated = task
                updated.calendarEventIdentifier = identifier
                updated.calendarLinkSource = .appSynced
                taskStore.update(updated)
                statusMessage = "已同步到日历"
            } catch {
                statusMessage = error.localizedDescription
            }
        }
    }

    private func toggleCompletion(_ task: TodoTask) {
        taskStore.toggleCompletion(task)
        guard let updated = taskStore.tasks.first(where: { $0.id == task.id }) else { return }
        syncReminder(for: updated)
    }

    private func saveEditedTask(_ task: TodoTask) {
        Task {
            var updated = task
            if updated.calendarLinkSource == .appSynced,
               updated.calendarEventIdentifier != nil {
                do {
                    _ = try await calendarSync.requestAccess()
                    let identifier = try calendarSync.upsertEvent(for: updated)
                    updated.calendarEventIdentifier = identifier
                    statusMessage = "已保存并更新日历"
                } catch {
                    statusMessage = "事项已保存，日历更新失败"
                }
            } else {
                statusMessage = "已保存修改"
            }

            taskStore.update(updated)
            syncReminder(for: updated)
            editingTask = nil
        }
    }

    private func deleteTask(_ task: TodoTask) {
        Task {
            if let identifier = task.calendarEventIdentifier,
               task.calendarLinkSource == .appSynced {
                do {
                    _ = try await calendarSync.requestAccess()
                    try calendarSync.deleteEvent(identifier: identifier)
                    statusMessage = "已删除事项和日历事件"
                } catch {
                    statusMessage = "事项已删除，日历删除失败"
                }
            }
            try? calendarSync.markReminderDeleted(for: task)
            taskStore.delete(task)
            removeSelections(for: [task.id])
        }
    }

    private func deleteTasks(_ tasks: [TodoTask]) {
        Task {
            guard !tasks.isEmpty else { return }

            var calendarDeleteFailures = 0
            for task in tasks {
                if let identifier = task.calendarEventIdentifier,
                   task.calendarLinkSource == .appSynced {
                    do {
                        _ = try await calendarSync.requestAccess()
                        try calendarSync.deleteEvent(identifier: identifier)
                    } catch {
                        calendarDeleteFailures += 1
                    }
                }
                try? calendarSync.markReminderDeleted(for: task)
                taskStore.delete(task)
            }

            removeSelections(for: tasks.map(\.id))
            if calendarDeleteFailures == 0 {
                statusMessage = "已删除 \(tasks.count) 个事项"
            } else {
                statusMessage = "已删除 \(tasks.count) 个事项，\(calendarDeleteFailures) 个日历事件删除失败"
            }
        }
    }

    private func removeSelections(for ids: [TodoTask.ID]) {
        let removed = Set(ids)
        selectedUpcomingIDs.subtract(removed)
        selectedCalendarIDs.subtract(removed)
        selectedImportedIDs.subtract(removed)
        selectedCompletedIDs.subtract(removed)
    }

    private func clearExpiredTasks() {
        Task {
            let tasksToDelete = expiredTasks
            guard !tasksToDelete.isEmpty else {
                statusMessage = "没有需要清理的事项"
                return
            }

            var calendarDeleteFailures = 0
            for task in tasksToDelete {
                if let identifier = task.calendarEventIdentifier,
                   task.calendarLinkSource == .appSynced {
                    do {
                        _ = try await calendarSync.requestAccess()
                        try calendarSync.deleteEvent(identifier: identifier)
                    } catch {
                        calendarDeleteFailures += 1
                    }
                }
                try? calendarSync.markReminderDeleted(for: task)
                taskStore.delete(task)
            }

            if calendarDeleteFailures == 0 {
                statusMessage = "已清理 \(tasksToDelete.count) 个过期事项"
            } else {
                statusMessage = "已清理 \(tasksToDelete.count) 个事项，\(calendarDeleteFailures) 个日历事件删除失败"
            }
        }
    }

    private func clearImportedTasks(source: TaskSource) {
        let count = taskStore.deleteImportedTasks(source: source)
        switch source {
        case .calendarImport:
            statusMessage = count == 0 ? "没有日历导入事项可清理" : "已清理 \(count) 个日历导入事项"
        case .reminderImport:
            statusMessage = count == 0 ? "没有提醒导入事项可清理" : "已清理 \(count) 个提醒导入事项"
        case .manual:
            statusMessage = count == 0 ? "没有手动事项可清理" : "已清理 \(count) 个手动事项"
        }
    }

    private func importCalendarEvents() {
        Task {
            do {
                let granted = try await calendarSync.requestAccess()
                guard granted else {
                    statusMessage = "日历权限未开启"
                    return
                }

                let calendar = Calendar.current
                let start = calendar.date(byAdding: .day, value: -1, to: Date()) ?? Date()
                let end = calendar.date(byAdding: .year, value: 1, to: Date()) ?? Date().addingTimeInterval(365 * 24 * 60 * 60)
                let existingIdentifiers = Set(taskStore.tasks.compactMap(\.calendarEventIdentifier))
                let importedTasks = try calendarSync.importCalendarEvents(
                    from: start,
                    to: end,
                    existingCalendarIdentifiers: existingIdentifiers
                )
                let count = taskStore.importTasks(importedTasks)
                statusMessage = count == 0 ? "没有新的日历事项可导入" : "已导入 \(count) 个日历事项"
            } catch {
                statusMessage = error.localizedDescription
            }
        }
    }

    private func importReminders() {
        Task {
            do {
                statusMessage = "正在导入提醒事项..."
                let granted = try await calendarSync.requestReminderAccess()
                guard granted else {
                    statusMessage = "提醒事项权限未开启"
                    return
                }

                let syncedChanges = try await calendarSync.importSyncedReminderChanges()
                _ = taskStore.applySyncedDeletedTaskIDs(syncedChanges.deletedIDs)
                _ = taskStore.importTasks(syncedChanges.tasks)
                let importedTasks = try await calendarSync.importReminders(existingReminderIdentifiers: Set(taskStore.tasks.compactMap(\.reminderIdentifier)))
                let count = taskStore.importTasks(importedTasks)
                statusMessage = count == 0 ? "没有新的提醒事项可导入" : "已导入 \(count) 个提醒事项"
            } catch {
                statusMessage = error.localizedDescription
            }
        }
    }

    private func resolveLocation(for task: TodoTask) {
        Task {
            guard let location = task.location else { return }
            let query = location.name.isEmpty ? location.address : location.name
            guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = query

            do {
                let response = try await MKLocalSearch(request: request).start()
                let candidates = response.mapItems.prefix(6).map { item in
                    TaskLocation(
                        name: item.name ?? query,
                        address: item.placemark.title ?? "",
                        latitude: item.placemark.coordinate.latitude,
                        longitude: item.placemark.coordinate.longitude
                    )
                }

                guard !candidates.isEmpty else {
                    statusMessage = "没有找到接近地点"
                    locationCandidatesByTaskID[task.id] = []
                    return
                }

                locationCandidatesByTaskID[task.id] = candidates
                statusMessage = "请选择一个地点"
            } catch {
                statusMessage = "地点查询失败"
            }
        }
    }

    private func selectLocation(_ location: TaskLocation, for task: TodoTask) {
        var updated = task
        updated.location = location
        taskStore.update(updated)
        syncReminder(for: updated)
        locationCandidatesByTaskID[task.id] = []
        statusMessage = "已选择：\(location.name)"
    }

    private func syncReminder(for task: TodoTask) {
        Task {
            do {
                let granted = try await calendarSync.requestReminderAccess()
                guard granted else { return }
                let identifier = try calendarSync.upsertReminder(for: task)
                taskStore.attachReminderIdentifier(identifier, to: task.id)
            } catch {
                statusMessage = "提醒事项同步失败"
            }
        }
    }

    private func syncRemindersIfNeeded() {
        guard Date().timeIntervalSince(lastReminderSyncDate) > 60 else { return }
        lastReminderSyncDate = Date()
        Task {
            guard CalendarSyncService.hasRemindersAccess else { return }
            do {
                let syncedChanges = try await calendarSync.importSyncedReminderChanges()
                _ = taskStore.applySyncedDeletedTaskIDs(syncedChanges.deletedIDs)
                _ = taskStore.importTasks(syncedChanges.tasks)
            } catch {
                return
            }
        }
    }
}
