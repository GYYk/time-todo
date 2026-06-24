import SwiftUI
import TodoCalendarCore

struct TaskEditorView: View {
    let task: TodoTask
    let onCancel: () -> Void
    let onSave: (TodoTask) -> Void

    @State private var title: String
    @State private var notes: String
    @State private var urgency: TaskUrgency
    @State private var startsAt: Date
    @State private var endsAt: Date
    @State private var hasExplicitTime: Bool
    @State private var usesTimeRange: Bool
    @State private var locationText: String
    @State private var source: TaskSource

    init(task: TodoTask, onCancel: @escaping () -> Void, onSave: @escaping (TodoTask) -> Void) {
        self.task = task
        self.onCancel = onCancel
        self.onSave = onSave
        _title = State(initialValue: task.title)
        _notes = State(initialValue: task.notes)
        _urgency = State(initialValue: task.urgency)
        _startsAt = State(initialValue: task.startsAt)
        _endsAt = State(initialValue: task.endsAt ?? task.startsAt.addingTimeInterval(30 * 60))
        _hasExplicitTime = State(initialValue: task.hasExplicitTime)
        _usesTimeRange = State(initialValue: task.endsAt != nil)
        _locationText = State(initialValue: task.location?.name ?? task.location?.address ?? "")
        _source = State(initialValue: task.source)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("编辑事项", systemImage: "square.and.pencil")
                    .font(.title2.bold())
                    .foregroundStyle(AppTheme.ink)
                Spacer()
                Button("取消", action: onCancel)
                Button("保存") {
                    save()
                }
                .buttonStyle(.borderedProminent)
                .tint(AppTheme.teal)
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            TextField("事项", text: $title)
                .textFieldStyle(.roundedBorder)

            Picker("紧急度", selection: $urgency) {
                ForEach(TaskUrgency.allCases) { item in
                    Label(item.title, systemImage: "flag.fill").tag(item)
                }
            }
            .pickerStyle(.segmented)

            Toggle("设置时间", isOn: $hasExplicitTime)
                .toggleStyle(.switch)

            if hasExplicitTime {
                DatePicker("开始", selection: $startsAt)
                    .datePickerStyle(.compact)

                Toggle("时间段", isOn: $usesTimeRange)
                    .toggleStyle(.switch)

                if usesTimeRange {
                    DatePicker("结束", selection: $endsAt)
                        .datePickerStyle(.compact)
                }
            }

            TextField("地点", text: $locationText)
                .textFieldStyle(.roundedBorder)

            Picker("来源", selection: $source) {
                Text("手动").tag(TaskSource.manual)
                Text("日历导入").tag(TaskSource.calendarImport)
                Text("提醒导入").tag(TaskSource.reminderImport)
            }
            .pickerStyle(.segmented)

            TextField("备注", text: $notes, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(3...6)

            if task.calendarLinkSource == .appSynced {
                Label("保存后会同步更新系统日历事件", systemImage: "calendar.badge.checkmark")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppTheme.muted)
            } else if task.calendarLinkSource == .imported {
                Label("这是从系统日历导入的事项，保存不会修改原生日历事件", systemImage: "calendar")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppTheme.muted)
            }
        }
        .padding(20)
        .frame(width: 520)
    }

    private func save() {
        var updated = task
        updated.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.notes = notes
        updated.urgency = urgency
        updated.hasExplicitTime = hasExplicitTime
        updated.startsAt = hasExplicitTime ? startsAt : Date().addingTimeInterval(60 * 60)
        updated.endsAt = hasExplicitTime && usesTimeRange ? normalizedEndDate() : nil
        updated.source = source

        let trimmedLocation = locationText.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.location = trimmedLocation.isEmpty ? nil : TaskLocation(name: trimmedLocation)

        onSave(updated)
    }

    private func normalizedEndDate() -> Date {
        if endsAt > startsAt {
            return endsAt
        }
        return startsAt.addingTimeInterval(30 * 60)
    }
}
