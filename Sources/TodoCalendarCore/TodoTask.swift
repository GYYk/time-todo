import Foundation

public struct TodoTask: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var notes: String
    public var urgency: TaskUrgency
    public var startsAt: Date
    public var endsAt: Date?
    public var hasExplicitTime: Bool
    public var location: TaskLocation?
    public var isCompleted: Bool
    public var completedAt: Date?
    public var calendarEventIdentifier: String?
    public var calendarLinkSource: CalendarLinkSource?
    public var reminderIdentifier: String?
    public var source: TaskSource
    public var createdAt: Date
    public var updatedAt: Date

    private enum CodingKeys: String, CodingKey {
        case id
        case title
        case notes
        case urgency
        case startsAt
        case endsAt
        case hasExplicitTime
        case location
        case isCompleted
        case completedAt
        case calendarEventIdentifier
        case calendarLinkSource
        case reminderIdentifier
        case source
        case createdAt
        case updatedAt
    }

    public init(
        id: UUID = UUID(),
        title: String,
        notes: String = "",
        urgency: TaskUrgency = .normal,
        startsAt: Date,
        endsAt: Date? = nil,
        hasExplicitTime: Bool = true,
        location: TaskLocation? = nil,
        isCompleted: Bool = false,
        completedAt: Date? = nil,
        calendarEventIdentifier: String? = nil,
        calendarLinkSource: CalendarLinkSource? = nil,
        reminderIdentifier: String? = nil,
        source: TaskSource = .manual,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.notes = notes
        self.urgency = urgency
        self.startsAt = startsAt
        self.endsAt = endsAt
        self.hasExplicitTime = hasExplicitTime
        self.location = location
        self.isCompleted = isCompleted
        self.completedAt = completedAt
        self.calendarEventIdentifier = calendarEventIdentifier
        self.calendarLinkSource = calendarLinkSource
        self.reminderIdentifier = reminderIdentifier
        self.source = source
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        notes = try container.decodeIfPresent(String.self, forKey: .notes) ?? ""
        urgency = try container.decodeIfPresent(TaskUrgency.self, forKey: .urgency) ?? .normal
        startsAt = try container.decode(Date.self, forKey: .startsAt)
        endsAt = try container.decodeIfPresent(Date.self, forKey: .endsAt)
        hasExplicitTime = try container.decodeIfPresent(Bool.self, forKey: .hasExplicitTime) ?? true
        location = try container.decodeIfPresent(TaskLocation.self, forKey: .location)
        isCompleted = try container.decodeIfPresent(Bool.self, forKey: .isCompleted) ?? false
        completedAt = try container.decodeIfPresent(Date.self, forKey: .completedAt)
        calendarEventIdentifier = try container.decodeIfPresent(String.self, forKey: .calendarEventIdentifier)
        calendarLinkSource = try container.decodeIfPresent(CalendarLinkSource.self, forKey: .calendarLinkSource)
        reminderIdentifier = try container.decodeIfPresent(String.self, forKey: .reminderIdentifier)
        source = try container.decodeIfPresent(TaskSource.self, forKey: .source) ??
            (calendarLinkSource == .imported ? .calendarImport : .manual)
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }

    public var displayLocation: String {
        guard let location, !location.isEmpty else { return "未设置地点" }
        if !location.name.isEmpty { return location.name }
        return location.address
    }

    public var effectiveEndDate: Date {
        endsAt ?? startsAt.addingTimeInterval(30 * 60)
    }

    public var displayTime: String {
        guard hasExplicitTime else { return "未设置时间" }
        if let endsAt, endsAt > startsAt {
            let start = startsAt.formatted(date: .abbreviated, time: .shortened)
            let sameDay = Calendar.current.isDate(startsAt, inSameDayAs: endsAt)
            let end = sameDay ? endsAt.formatted(date: .omitted, time: .shortened) : endsAt.formatted(date: .abbreviated, time: .shortened)
            return "\(start) - \(end)"
        }
        return startsAt.formatted(date: .abbreviated, time: .shortened)
    }

    public var compactDisplayTime: String {
        guard hasExplicitTime else { return "未设置时间" }
        if let endsAt, endsAt > startsAt {
            let start = startsAt.formatted(date: .omitted, time: .shortened)
            let sameDay = Calendar.current.isDate(startsAt, inSameDayAs: endsAt)
            let end = sameDay ? endsAt.formatted(date: .omitted, time: .shortened) : endsAt.formatted(date: .numeric, time: .omitted)
            return "\(start)-\(end)"
        }
        return startsAt.formatted(date: .omitted, time: .shortened)
    }
}

public enum CalendarLinkSource: String, Codable, Sendable {
    case appSynced
    case imported
}

public enum TaskSource: String, Codable, Sendable {
    case manual
    case calendarImport
    case reminderImport

    public var title: String {
        switch self {
        case .manual: "手动"
        case .calendarImport: "日历导入"
        case .reminderImport: "提醒导入"
        }
    }
}
