import Foundation

public enum TaskUrgency: String, Codable, CaseIterable, Identifiable, Sendable {
    case low
    case normal
    case high
    case critical

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .low: "低"
        case .normal: "普通"
        case .high: "紧急"
        case .critical: "非常紧急"
        }
    }

    public var sortRank: Int {
        switch self {
        case .critical: 0
        case .high: 1
        case .normal: 2
        case .low: 3
        }
    }

    public var accentHex: String {
        switch self {
        case .low: "#2E7D6F"
        case .normal: "#2F6FDB"
        case .high: "#D97706"
        case .critical: "#C92A2A"
        }
    }
}
