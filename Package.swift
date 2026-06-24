// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "TodoCalendar",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "TodoCalendarCore",
            targets: ["TodoCalendarCore"]
        ),
        .executable(
            name: "TodoCalendarSmokeTests",
            targets: ["TodoCalendarSmokeTests"]
        ),
        .executable(
            name: "TodoCalendarMacApp",
            targets: ["TodoCalendarMacApp"]
        )
    ],
    targets: [
        .target(
            name: "TodoCalendarCore",
            path: "Sources/TodoCalendarCore"
        ),
        .executableTarget(
            name: "TodoCalendarMacApp",
            dependencies: ["TodoCalendarCore"],
            path: "Apps/TodoCalendarApp",
            exclude: ["Assets.xcassets"]
        ),
        .executableTarget(
            name: "TodoCalendarSmokeTests",
            dependencies: ["TodoCalendarCore"],
            path: "Tools/TodoCalendarSmokeTests"
        )
    ]
)
