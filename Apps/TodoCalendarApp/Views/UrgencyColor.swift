import SwiftUI
import TodoCalendarCore

extension TaskUrgency {
    var color: Color {
        switch self {
        case .low: Color(red: 0.18, green: 0.49, blue: 0.44)
        case .normal: Color(red: 0.18, green: 0.44, blue: 0.86)
        case .high: Color(red: 0.85, green: 0.47, blue: 0.04)
        case .critical: Color(red: 0.79, green: 0.16, blue: 0.16)
        }
    }
}
