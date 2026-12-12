import AppKit
import Foundation
import Observation
import UserNotifications

@MainActor
@Observable
final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    private static let phaseCategoryID = "POMODORO_PHASE_COMPLETE"
    private static let startNextActionID = "START_NEXT_PHASE"

    var authorizationStatus: UNAuthorizationStatus = .notDetermined
    var onStartNextPhase: (() -> Void)?

    private var hasBundleIdentifier: Bool {
        Bundle.main.bundleIdentifier != nil
    }

    override init() {
        super.init()
        guard hasBundleIdentifier else { return }
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        registerCategories(on: center)
        refreshAuthorizationStatus()
    }

    func requestAuthorizationIfNeeded() {
        guard hasBundleIdentifier else { return }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound, .badge]) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.refreshAuthorizationStatus()
            }
        }
    }

    func refreshAuthorizationStatus() {
        guard hasBundleIdentifier else { return }
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            let status = settings.authorizationStatus
            Task { @MainActor [weak self] in
                self?.authorizationStatus = status
            }
        }
    }

    func openNotificationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    func sendPhaseCompletedNotification(
        completedPhase: PomodoroPhase,
        nextPhase: PomodoroPhase,
        isTest: Bool = false
    ) {
        guard hasBundleIdentifier else { return }

        let content = UNMutableNotificationContent()
        switch completedPhase {
        case .focus:
            content.title = isTest
                ? "Prueba: ¡Bloque de enfoque completado!"
                : "¡Bloque de enfoque completado!"
            content.body = "Es momento de un \(nextPhase.title.lowercased()). El bloqueo de dominios se ha desactivado."
        case .shortBreak, .longBreak:
            content.title = isTest
                ? "Prueba: \(completedPhase.title) terminado"
                : "\(completedPhase.title) terminado"
            content.body = "Listo para iniciar el siguiente bloque de enfoque."
        }
        content.sound = nil // SoundManager handles our custom glass audio chime
        content.categoryIdentifier = Self.phaseCategoryID
        content.interruptionLevel = .timeSensitive

        let request = UNNotificationRequest(
            identifier: "pomodoro.phase.\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    private func registerCategories(on center: UNUserNotificationCenter) {
        let startNextAction = UNNotificationAction(
            identifier: Self.startNextActionID,
            title: "Iniciar siguiente fase",
            options: [.foreground]
        )
        let category = UNNotificationCategory(
            identifier: Self.phaseCategoryID,
            actions: [startNextAction],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
    }

    // MARK: - UNUserNotificationCenterDelegate

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let actionID = response.actionIdentifier
        Task { @MainActor [weak self] in
            if actionID == Self.startNextActionID {
                self?.onStartNextPhase?()
            }
        }
        completionHandler()
    }
}
