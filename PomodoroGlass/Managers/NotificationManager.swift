import AppKit
import Foundation
import Observation
import UserNotifications

@MainActor
@Observable
final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    private static let phaseCategoryID = "POMODORO_PHASE_COMPLETE"
    private static let startNextActionID = "START_NEXT_PHASE"

    private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    var isSystemNotificationsEnabled: Bool = true
    var onStartNextPhase: (() -> Void)?

    private var hasConfiguredCenter = false

    var isBundledApp: Bool {
        Bundle.main.bundleIdentifier != nil && Bundle.main.bundleURL.pathExtension == "app"
    }

    override init() {
        super.init()
    }

    func configure() {
        guard isBundledApp, !hasConfiguredCenter else { return }
        hasConfiguredCenter = true

        let center = UNUserNotificationCenter.current()
        center.delegate = self
        registerCategories(on: center)
        refreshAuthorizationStatusAndRequestIfNeeded()
    }

    func requestAuthorizationIfNeeded() {
        guard isBundledApp else { return }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound, .badge]) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.refreshAuthorizationStatus()
            }
        }
    }

    func refreshAuthorizationStatus() {
        guard isBundledApp else { return }
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            let status = settings.authorizationStatus
            Task { @MainActor [weak self] in
                self?.authorizationStatus = status
            }
        }
    }

    private func refreshAuthorizationStatusAndRequestIfNeeded() {
        guard isBundledApp else { return }
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            let status = settings.authorizationStatus
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.authorizationStatus = status
                if status == .notDetermined {
                    self.requestAuthorizationIfNeeded()
                }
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
        guard isBundledApp, isSystemNotificationsEnabled else { return }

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
        Task { @MainActor [weak self] in
            if self?.isSystemNotificationsEnabled == true {
                completionHandler([.banner, .list, .sound])
            } else {
                completionHandler([])
            }
        }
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
