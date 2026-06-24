#if os(macOS)
import AppKit
import SwiftUI
import TodoCalendarCore

@MainActor
final class MacStatusBarController: NSObject {
    static let shared = MacStatusBarController()

    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private weak var taskStore: TaskStore?

    func install(taskStore: TaskStore) {
        self.taskStore = taskStore
        guard statusItem == nil else { return }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem = item

        if let button = item.button {
            button.image = NSImage(
                systemSymbolName: "calendar.badge.clock",
                accessibilityDescription: "时间待办"
            )
            button.title = ""
            button.imagePosition = .imageOnly
            button.target = self
            button.action = #selector(togglePopover(_:))
            button.toolTip = "时间待办"
        }

        let popover = NSPopover()
        popover.behavior = .transient
        popover.contentSize = NSSize(width: 430, height: 690)
        popover.contentViewController = NSHostingController(
            rootView: MenuBarQuickEntryView(onOpenMainWindow: Self.openMainWindow)
                .environmentObject(taskStore)
        )
        self.popover = popover
    }

    func setVisible(_ isVisible: Bool, taskStore: TaskStore) {
        if isVisible {
            install(taskStore: taskStore)
        } else {
            if let popover, popover.isShown {
                popover.performClose(nil)
            }
            if let statusItem {
                NSStatusBar.system.removeStatusItem(statusItem)
            }
            statusItem = nil
            popover = nil
        }
    }

    @objc private func togglePopover(_ sender: NSStatusBarButton) {
        guard let popover else { return }

        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private static func openMainWindow() {
        if let window = NSApp.windows.first(where: { !$0.isMiniaturized && $0.canBecomeMain }) {
            window.makeKeyAndOrderFront(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
    }
}
#endif
