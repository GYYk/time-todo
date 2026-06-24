#if os(macOS)
import AppKit
import MapKit
import SwiftUI
import TodoCalendarCore

struct MenuBarQuickEntryView: View {
    @EnvironmentObject private var taskStore: TaskStore
    var onOpenMainWindow: () -> Void = {}
    @State private var statusMessage: String?
    @State private var locationCandidatesByTaskID: [TodoTask.ID: [TaskLocation]] = [:]
    @State private var calendarSync = CalendarSyncService()

    private var nextTasks: [TodoTask] {
        Array(taskStore.upcomingTasks.prefix(4))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "calendar.badge.clock")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(AppTheme.teal)
                    .frame(width: 30, height: 30)
                    .background(AppTheme.subtleFill, in: RoundedRectangle(cornerRadius: 8))

                VStack(alignment: .leading, spacing: 2) {
                    Text("时间待办")
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(AppTheme.ink)
                    Text("快速语音或文字录入")
                        .font(.caption)
                        .foregroundStyle(AppTheme.muted)
                }

                Spacer()

                Button {
                    onOpenMainWindow()
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                }
                .buttonStyle(.borderless)
                .help("打开主窗口")
            }

            TaskComposerView(onAddTask: syncReminder)

            if let statusMessage {
                Label(statusMessage, systemImage: "location.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(AppTheme.muted)
                    .lineLimit(2)
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("接下来", systemImage: "clock")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.ink)
                    Spacer()
                    Text("\(taskStore.upcomingTasks.count)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.muted)
                }

                if nextTasks.isEmpty {
                    Text("没有待办事项")
                        .font(.caption)
                        .foregroundStyle(AppTheme.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 8)
                } else {
                    ForEach(nextTasks) { task in
                        CompactTaskLine(
                            task: task,
                            locationCandidates: locationCandidatesByTaskID[task.id] ?? [],
                            onResolveLocation: { resolveLocation(for: task) },
                            onSelectLocation: { selectLocation($0, for: task) },
                            onComplete: { toggleCompletion(task) }
                        )
                    }
                }
            }
            .padding(12)
            .background(AppTheme.panel, in: RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(AppTheme.panelStroke, lineWidth: 1)
            )

            HStack {
                Button {
                    _ = taskStore.undoLastChange()
                } label: {
                    Label("撤销", systemImage: "arrow.uturn.backward")
                }

                Spacer()

                Button {
                    onOpenMainWindow()
                } label: {
                    Label("主窗口", systemImage: "macwindow")
                }

                Button("退出") {
                    NSApp.terminate(nil)
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(14)
        .frame(width: 430)
        .background(
            LinearGradient(
                colors: [AppTheme.pageTop, AppTheme.pageBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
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
        syncReminder(updated)
        locationCandidatesByTaskID[task.id] = []
        statusMessage = "已选择：\(location.name)"
    }

    private func toggleCompletion(_ task: TodoTask) {
        taskStore.toggleCompletion(task)
        guard let updated = taskStore.tasks.first(where: { $0.id == task.id }) else { return }
        syncReminder(updated)
    }

    private func syncReminder(_ task: TodoTask) {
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
}

private struct CompactTaskLine: View {
    let task: TodoTask
    let locationCandidates: [TaskLocation]
    let onResolveLocation: () -> Void
    let onSelectLocation: (TaskLocation) -> Void
    let onComplete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .top, spacing: 9) {
                Circle()
                    .fill(task.urgency.color)
                    .frame(width: 8, height: 8)
                    .padding(.top, 5)

                VStack(alignment: .leading, spacing: 2) {
                    Text(task.title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppTheme.ink)
                        .lineLimit(1)
                    Text(task.displayTime)
                        .font(.caption2)
                        .foregroundStyle(AppTheme.muted)
                        .lineLimit(1)
                    if task.location != nil {
                        Label(task.displayLocation, systemImage: shouldShowResolveLocation ? "antenna.radiowaves.left.and.right" : "mappin.and.ellipse")
                            .font(.caption2)
                            .foregroundStyle(shouldShowResolveLocation ? AppTheme.blue : AppTheme.muted)
                            .lineLimit(1)
                    }
                }

                Spacer()

                if shouldShowResolveLocation {
                    Button(action: onResolveLocation) {
                        Image(systemName: "antenna.radiowaves.left.and.right")
                    }
                    .buttonStyle(.borderless)
                    .help("获取位置")
                }

                Button(action: onComplete) {
                    Image(systemName: "checkmark.circle")
                }
                .buttonStyle(.borderless)
                .help("完成")
            }

            if !locationCandidates.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(locationCandidates, id: \.self) { candidate in
                        Button {
                            onSelectLocation(candidate)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(candidate.name)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(AppTheme.ink)
                                if !candidate.address.isEmpty {
                                    Text(candidate.address)
                                        .font(.caption2)
                                        .foregroundStyle(AppTheme.muted)
                                        .lineLimit(2)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(7)
                            .background(AppTheme.subtleFill, in: RoundedRectangle(cornerRadius: 7))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.leading, 17)
            }
        }
        .padding(.vertical, 5)
    }

    private var shouldShowResolveLocation: Bool {
        guard let location = task.location,
              !location.isEmpty,
              location.latitude == nil || location.longitude == nil else {
            return false
        }
        return true
    }
}
#endif
