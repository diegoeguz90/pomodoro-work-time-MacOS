import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillTerminate(_ notification: Notification) {
        let client = BlockerClient()
        client.clearBlockSynchronouslyOnExit()
    }
}

@main
struct PomodoroGlassApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var manager = PomodoroManager()

    var body: some Scene {
        MenuBarExtra {
            PopoverRootView(manager: manager)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: manager.isRunning ? manager.currentPhase.symbolName : "timer")
                    .font(.system(size: 13, weight: .medium))

                if manager.shouldShowMenuBarCountdown {
                    Text(manager.formattedTime)
                        .font(.system(size: 12, weight: .medium))
                        .monospacedDigit()
                }
            }
        }
        .menuBarExtraStyle(.window)
    }
}
