import Foundation

@main
struct NotificationManagerTests {
    static func assertEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String) {
        if actual != expected {
            fputs("FAIL: \(message) — expected \(expected), got \(actual)\n", stderr)
            exit(1)
        }
    }

    static func assertTrue(_ condition: Bool, _ message: String) {
        if !condition {
            fputs("FAIL: \(message)\n", stderr)
            exit(1)
        }
    }

    @MainActor
    static func main() {
        let manager = NotificationManager()
        assertTrue(!manager.isBundledApp, "isBundledApp must be false in CLI test binary")
        assertTrue(manager.isSystemNotificationsEnabled, "System notifications should default to enabled")

        // Calling UNUserNotificationCenter methods outside a .app bundle must be safe no-ops
        manager.configure()
        manager.requestAuthorizationIfNeeded()
        manager.refreshAuthorizationStatus()
        manager.sendPhaseCompletedNotification(
            completedPhase: .focus,
            nextPhase: .shortBreak,
            isTest: true
        )

        manager.isSystemNotificationsEnabled = false
        assertEqual(manager.isSystemNotificationsEnabled, false, "isSystemNotificationsEnabled should be toggleable")

        print("ALL NOTIFICATION TESTS PASSED")
    }
}
