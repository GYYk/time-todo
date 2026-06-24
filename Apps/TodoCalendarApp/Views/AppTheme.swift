import SwiftUI

enum AppTheme {
    static let workspaceBackground = LinearGradient(
        colors: [
            Color(red: 0.95, green: 0.96, blue: 0.94),
            Color(red: 0.89, green: 0.93, blue: 0.92)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    static let pageTop = Color(red: 0.95, green: 0.96, blue: 0.94)
    static let pageBottom = Color(red: 0.89, green: 0.93, blue: 0.92)
    static let sidebarBackground = Color(red: 0.91, green: 0.94, blue: 0.93)
    static let railBackground = Color(red: 0.92, green: 0.94, blue: 0.91)
    static let sidebarTile = Color(red: 0.95, green: 0.97, blue: 0.96)
    static let panel = Color(red: 0.985, green: 0.975, blue: 0.94)
    static let rowBackground = Color(red: 0.975, green: 0.965, blue: 0.925)
    static let rowSelected = Color(red: 0.965, green: 0.98, blue: 0.965)
    static let panelStroke = Color(red: 0.10, green: 0.16, blue: 0.15).opacity(0.10)
    static let subtleFill = Color(red: 0.14, green: 0.20, blue: 0.19).opacity(0.055)
    static let ink = Color(red: 0.10, green: 0.13, blue: 0.13)
    static let muted = Color(red: 0.39, green: 0.44, blue: 0.43)
    static let teal = Color(red: 0.05, green: 0.45, blue: 0.40)
    static let blue = Color(red: 0.18, green: 0.38, blue: 0.72)
    static let gold = Color(red: 0.77, green: 0.51, blue: 0.15)
    static let completed = Color(red: 0.38, green: 0.47, blue: 0.45)
}

extension View {
    func panelSurface(cornerRadius: CGFloat = 8) -> some View {
        self
            .background(AppTheme.panel, in: RoundedRectangle(cornerRadius: cornerRadius))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(AppTheme.panelStroke, lineWidth: 1)
            )
    }
}
