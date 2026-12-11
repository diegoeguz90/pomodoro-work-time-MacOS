import Foundation
import UserNotifications

@MainActor
final class NotificationManager {
    private var hasBundleIdentifier: Bool {
        Bundle.main.bundleIdentifier != nil
    }

    func requestAuthorizationIfNeeded() {
        guard hasBundleIdentifier else { return }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func sendPhaseCompletedNotification(completedPhase: PomodoroPhase, nextPhase: PomodoroPhase) {
        guard hasBundleIdentifier else { return }

        let content = UNMutableNotificationContent()
        switch completedPhase {
        case .focus:
            content.title = "¡Bloque de enfoque completado!"
            content.body = "Es momento de un \(nextPhase.title.lowercased()). El bloqueo de dominios se ha desactivado."
        case .shortBreak, .longBreak:
            content.title = "\(completedPhase.title) terminado"
            content.body = "Listo para iniciar el siguiente bloque de enfoque."
        }
        content.sound = nil // SoundManager handles our custom glass audio chime

        let request = UNNotificationRequest(
            identifier: "pomodoro.phase.\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
}
