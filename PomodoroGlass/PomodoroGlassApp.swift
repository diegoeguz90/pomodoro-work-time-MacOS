import AppKit
import Observation
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let manager = PomodoroManager()
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        manager.notificationManager.configure()

        let rootView = PopoverRootView(manager: manager)
        let hostingController = NSHostingController(rootView: rootView)
        hostingController.sizingOptions = [.preferredContentSize]

        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = hostingController
        self.popover = popover

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.target = self
            button.action = #selector(togglePopover(_:))
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        }
        self.statusItem = item

        updateStatusItem()
        observeManagerForStatusItem()
    }

    func applicationWillTerminate(_ notification: Notification) {
        manager.blockerClient.clearBlockSynchronouslyOnExit()
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem?.button, let popover else { return }

        if popover.isShown {
            popover.performClose(sender)
        } else {
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    private func updateStatusItem() {
        guard let button = statusItem?.button else { return }

        let symbolName = manager.isRunning ? manager.currentPhase.symbolName : "timer"
        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Pomodoro Glass")?
            .withSymbolConfiguration(config)
        image?.isTemplate = true
        button.image = image

        if manager.shouldShowMenuBarCountdown {
            button.title = " \(manager.formattedTime)"
            button.imagePosition = .imageLeading
        } else {
            button.title = ""
            button.imagePosition = .imageOnly
        }
    }

    private func observeManagerForStatusItem() {
        withObservationTracking {
            _ = manager.isRunning
            _ = manager.currentPhase
            _ = manager.shouldShowMenuBarCountdown
            _ = manager.formattedTime
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.updateStatusItem()
                self?.observeManagerForStatusItem()
            }
        }
    }
}

@main
enum PomodoroGlassMain {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
