import SwiftUI
import TodoCalendarCore

struct TaskRowView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let task: TodoTask
    let isSelected: Bool
    let locationCandidates: [TaskLocation]
    let onToggleSelection: () -> Void
    let onToggle: () -> Void
    let onResolveLocation: () -> Void
    let onSelectLocation: (TaskLocation) -> Void
    let onToggleCalendar: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    private var dateText: String {
        task.displayTime
    }

    private var calendarLabel: String {
        switch task.calendarLinkSource {
        case .appSynced:
            "已同步"
        case .imported:
            "来自日历"
        case nil:
            task.calendarEventIdentifier == nil ? "加入日历" : "已同步"
        }
    }

    private var calendarIcon: String {
        switch task.calendarLinkSource {
        case .appSynced:
            "calendar.badge.checkmark"
        case .imported:
            "calendar"
        case nil:
            task.calendarEventIdentifier == nil ? "calendar.badge.plus" : "calendar.badge.checkmark"
        }
    }

    private var calendarTint: Color {
        switch task.calendarLinkSource {
        case .appSynced:
            .green
        case .imported:
            AppTheme.gold
        case nil:
            task.calendarEventIdentifier == nil ? .accentColor : .green
        }
    }

    private var sourceTint: Color {
        switch task.source {
        case .manual:
            AppTheme.muted
        case .calendarImport:
            AppTheme.gold
        case .reminderImport:
            AppTheme.blue
        }
    }

    private var sourceIcon: String {
        switch task.source {
        case .manual:
            "square.and.pencil"
        case .calendarImport:
            "calendar"
        case .reminderImport:
            "checklist"
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: usesCompactLayout ? 9 : 12) {
            Button(action: onToggleSelection) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                    .frame(width: usesCompactLayout ? 30 : 22, height: usesCompactLayout ? 30 : 22)
            }
            .buttonStyle(.plain)
            .help(isSelected ? "取消选择" : "选择事项")

            RoundedRectangle(cornerRadius: 3)
                .fill(task.urgency.color)
                .frame(width: 5)

            VStack(alignment: .leading, spacing: usesCompactLayout ? 9 : 10) {
                Group {
                    if usesCompactLayout {
                        VStack(alignment: .leading, spacing: 8) {
                            titleText
                            taskBadges
                        }
                    } else {
                        HStack(alignment: .firstTextBaseline) {
                            titleText
                            Spacer(minLength: 12)
                            taskBadges
                        }
                    }
                }

                Group {
                    if usesCompactLayout {
                        VStack(alignment: .leading, spacing: 7) {
                            timePill
                            locationPill
                        }
                    } else {
                        HStack(spacing: 8) {
                            timePill
                            locationPill
                        }
                    }
                }

                if !locationCandidates.isEmpty {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("选择地点")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.muted)

                        ForEach(locationCandidates, id: \.self) { candidate in
                            Button {
                                onSelectLocation(candidate)
                            } label: {
                                HStack(alignment: .top, spacing: 9) {
                                    Image(systemName: "mappin.and.ellipse")
                                        .foregroundStyle(AppTheme.blue)
                                        .frame(width: 18)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(candidate.name)
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(AppTheme.ink)
                                        if !candidate.address.isEmpty {
                                            Text(candidate.address)
                                                .font(.caption2)
                                                .foregroundStyle(AppTheme.muted)
                                                .lineLimit(2)
                                        }
                                    }
                                    Spacer()
                                }
                                .padding(9)
                                .background(AppTheme.subtleFill, in: RoundedRectangle(cornerRadius: 7))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                actionGrid
            }
        }
        .padding(.horizontal, usesCompactLayout ? 11 : 13)
        .padding(.vertical, usesCompactLayout ? 11 : 12)
        .background(isSelected ? AppTheme.rowSelected : AppTheme.rowBackground, in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isSelected ? Color.accentColor.opacity(0.55) : AppTheme.panelStroke, lineWidth: isSelected ? 1.4 : 1)
        )
        .opacity(task.isCompleted ? 0.52 : 1)
    }

    private var titleText: some View {
        Text(task.title)
            .font(.system(size: usesCompactLayout ? 17 : 16, weight: .semibold, design: .rounded))
            .strikethrough(task.isCompleted, color: .black)
            .foregroundStyle(task.isCompleted ? .secondary : .primary)
            .lineLimit(usesCompactLayout ? 3 : 2)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var taskBadges: some View {
        HStack(spacing: 7) {
            Text(task.urgency.title)
                .font(.caption2.weight(.bold))
                .foregroundStyle(task.urgency.color)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(task.urgency.color.opacity(0.12), in: Capsule())

            Label(task.source.title, systemImage: sourceIcon)
                .font(.caption2.weight(.bold))
                .foregroundStyle(sourceTint)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(sourceTint.opacity(0.12), in: Capsule())

            if usesCompactLayout {
                Spacer(minLength: 0)
            }
        }
    }

    private var timePill: some View {
        Label(dateText, systemImage: "calendar.badge.clock")
            .font(.caption.weight(.semibold))
            .foregroundStyle(AppTheme.ink)
            .lineLimit(usesCompactLayout ? 2 : 1)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Color.white.opacity(0.70), in: Capsule())
    }

    private var locationPill: some View {
        Button(action: shouldShowResolveLocation ? onResolveLocation : {}) {
            Label(task.displayLocation, systemImage: shouldShowResolveLocation ? "antenna.radiowaves.left.and.right" : "mappin.and.ellipse")
                .font(.caption.weight(.medium))
                .foregroundStyle(shouldShowResolveLocation ? AppTheme.blue : AppTheme.muted)
                .lineLimit(1)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.62), in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!shouldShowResolveLocation)
        .help(shouldShowResolveLocation ? "点击获取最接近的位置" : "已定位")
    }

    @ViewBuilder
    private var actionGrid: some View {
        if usesCompactLayout {
            HStack(spacing: 8) {
                rowAction(
                    title: task.isCompleted ? "恢复" : "完成",
                    systemImage: task.isCompleted ? "arrow.uturn.left" : "checkmark.circle",
                    tint: task.isCompleted ? AppTheme.completed : AppTheme.teal,
                    filled: true,
                    action: onToggle
                )

                rowAction(
                    title: calendarLabel,
                    systemImage: calendarIcon,
                    tint: calendarTint,
                    action: onToggleCalendar
                )
                .help(task.calendarLinkSource == .imported ? "这是从系统日历导入的事项，不会删除原生日历事件" : "同步到系统日历，再次点击可从系统日历移除")

                Menu {
                    if shouldShowResolveLocation {
                        Button {
                            onResolveLocation()
                        } label: {
                            Label("定位", systemImage: "antenna.radiowaves.left.and.right")
                        }
                    }

                    Button {
                        onEdit()
                    } label: {
                        Label("编辑", systemImage: "square.and.pencil")
                    }

                    Button(role: .destructive) {
                        onDelete()
                    } label: {
                        Label("删除", systemImage: "trash")
                    }
                } label: {
                    Label("更多", systemImage: "ellipsis.circle")
                        .font(.caption2.weight(.bold))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .foregroundStyle(AppTheme.muted)
                        .background(AppTheme.muted.opacity(0.10), in: Capsule())
                        .overlay(
                            Capsule()
                                .stroke(AppTheme.muted.opacity(0.16), lineWidth: 1)
                        )
                }
                .menuStyle(.button)
            }
        } else {
            HStack(spacing: 12) {
                rowAction(
                    title: task.isCompleted ? "恢复" : "完成",
                    systemImage: task.isCompleted ? "arrow.uturn.left" : "checkmark.circle",
                    tint: task.isCompleted ? AppTheme.completed : AppTheme.teal,
                    filled: true,
                    action: onToggle
                )

                if shouldShowResolveLocation {
                    rowAction(
                        title: "定位",
                        systemImage: "antenna.radiowaves.left.and.right",
                        tint: AppTheme.blue,
                        action: onResolveLocation
                    )
                    .help("手动查找最接近的地图地点")
                }

                rowAction(
                    title: calendarLabel,
                    systemImage: calendarIcon,
                    tint: calendarTint,
                    action: onToggleCalendar
                )
                .help(task.calendarLinkSource == .imported ? "这是从系统日历导入的事项，不会删除原生日历事件" : "同步到系统日历，再次点击可从系统日历移除")

                rowAction(
                    title: "编辑",
                    systemImage: "square.and.pencil",
                    tint: AppTheme.muted,
                    action: onEdit
                )

                rowAction(
                    title: "删除",
                    systemImage: "trash",
                    tint: .red,
                    action: onDelete
                )
            }
        }
    }


    private func rowAction(
        title: String,
        systemImage: String,
        tint: Color,
        filled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.caption2.weight(.bold))
                .lineLimit(1)
                .frame(maxWidth: usesCompactLayout ? .infinity : nil)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .foregroundStyle(filled ? Color.white : tint)
                .background(filled ? tint : tint.opacity(0.10), in: Capsule())
                .overlay(
                    Capsule()
                        .stroke(filled ? Color.clear : tint.opacity(0.16), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private var shouldShowResolveLocation: Bool {
        guard let location = task.location,
              !location.isEmpty,
              location.latitude == nil || location.longitude == nil else {
            return false
        }
        return true
    }

    private var usesCompactLayout: Bool {
        #if os(iOS)
        horizontalSizeClass == .compact
        #else
        false
        #endif
    }
}
