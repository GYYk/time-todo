import SwiftUI
import TodoCalendarCore
#if canImport(WidgetKit)
import WidgetKit
#endif

#if os(macOS)
import AppKit
#endif

@main
struct TodoCalendarApp: App {
    @StateObject private var taskStore = TaskStore()
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("showsMenuBarItem") private var showsMenuBarItem = true

    var body: some Scene {
        WindowGroup("时间待办", id: "main") {
            ContentView()
                .environmentObject(taskStore)
                .onChange(of: scenePhase) { _, phase in
                    guard phase == .active else { return }
                    taskStore.reloadFromSharedStorageIfChanged()
                }
                #if os(macOS)
                .onAppear {
                    taskStore.reloadFromSharedStorageIfChanged()
                    MacStatusBarController.shared.setVisible(showsMenuBarItem, taskStore: taskStore)
                    taskStore.save(recordUndo: false)
#if canImport(WidgetKit)
                    WidgetCenter.shared.reloadAllTimelines()
#endif
                }
                .onChange(of: showsMenuBarItem) { _, isVisible in
                    MacStatusBarController.shared.setVisible(isVisible, taskStore: taskStore)
                }
                #endif
                .onOpenURL { _ in
                    bringMainWindowForward()
                }
        }
    }

    private func bringMainWindowForward() {
        #if os(macOS)
        NSApp.activate(ignoringOtherApps: true)
        if let window = NSApp.windows.first(where: { !$0.isMiniaturized && $0.canBecomeMain }) {
            window.makeKeyAndOrderFront(nil)
        }
        #endif
    }
}
