import AppKit
import Foundation
import Observation

@MainActor
@Observable
final class PomodoroManager {
    var currentPhase: PomodoroPhase = .focus
    var isRunning: Bool = false
    var hasStartedSession: Bool = false
    var remainingSeconds: TimeInterval
    var completedFocusCycles: Int = 0

    var settings: PomodoroSettings {
        didSet {
            saveSettings()
            soundManager.volume = settings.soundVolume
            soundManager.isMuted = settings.isMuted
            if !isRunning && !hasStartedSession {
                remainingSeconds = settings.duration(for: currentPhase)
            }
        }
    }

    var blockedDomains: [BlockedDomain] {
        didSet {
            saveDomains()
            syncBlockerStateIfNeeded()
        }
    }

    let blockerClient: BlockerClient
    let soundManager: SoundManager
    let notificationManager: NotificationManager
    let phaseAlertController: PhaseAlertWindowController

    private var targetEndDate: Date?
    private var tickTimer: Timer?
    private var lastDisplayedSecond: Int = -1
    private var wakeObserver: NSObjectProtocol?

    private static let settingsKey = "pomodoro.glass.settings.v1"
    private static let domainsKey = "pomodoro.glass.domains.v1"

    var totalPhaseDuration: TimeInterval {
        settings.duration(for: currentPhase)
    }

    var progress: Double {
        let total = max(1.0, totalPhaseDuration)
        return min(1.0, max(0.0, 1.0 - (remainingSeconds / total)))
    }

    var formattedTime: String {
        let totalSeconds = max(0, Int(ceil(remainingSeconds)))
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    var shouldShowMenuBarCountdown: Bool {
        isRunning || hasStartedSession
    }

    var activeBlockedDomainStrings: [String] {
        blockedDomains.filter(\.isEnabled).map(\.domain)
    }

    init(
        blockerClient: BlockerClient? = nil,
        soundManager: SoundManager? = nil,
        notificationManager: NotificationManager? = nil,
        phaseAlertController: PhaseAlertWindowController? = nil
    ) {
        let resolvedBlocker = blockerClient ?? BlockerClient()
        let resolvedSound = soundManager ?? SoundManager()
        let resolvedNotifications = notificationManager ?? NotificationManager()
        let resolvedAlertController = phaseAlertController ?? PhaseAlertWindowController()

        self.blockerClient = resolvedBlocker
        self.soundManager = resolvedSound
        self.notificationManager = resolvedNotifications
        self.phaseAlertController = resolvedAlertController

        let loadedSettings = Self.loadSettings()
        self.settings = loadedSettings
        self.blockedDomains = Self.loadDomains()
        self.remainingSeconds = loadedSettings.duration(for: .focus)

        resolvedSound.volume = loadedSettings.soundVolume
        resolvedSound.isMuted = loadedSettings.isMuted

        resolvedNotifications.requestAuthorizationIfNeeded()
        resolvedNotifications.onStartNextPhase = { [weak self] in
            self?.startOrResume()
        }

        // Fail-safe: on app launch, no focus session is active, so clear any residual /etc/hosts block.
        resolvedBlocker.clearBlock()

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.reconcileTimerWithTargetDate()
            }
        }
    }

    // MARK: - Timer Controls

    func toggleStartPause() {
        if isRunning {
            pause()
        } else {
            startOrResume()
        }
    }

    func startOrResume() {
        guard !isRunning else { return }
        phaseAlertController.dismiss()
        let isFreshStart = !hasStartedSession
        hasStartedSession = true
        isRunning = true

        if remainingSeconds <= 0 {
            remainingSeconds = totalPhaseDuration
        }

        targetEndDate = Date().addingTimeInterval(remainingSeconds)
        lastDisplayedSecond = Int(ceil(remainingSeconds))
        startTickTimer()

        if currentPhase == .focus {
            if isFreshStart || settings.transitionSoundsEnabled {
                soundManager.playFocusStart()
            }
            blockerClient.applyBlock(domains: activeBlockedDomainStrings)
        } else {
            blockerClient.clearBlock()
        }
    }

    func pause() {
        guard isRunning else { return }
        reconcileTimerWithTargetDate()
        isRunning = false
        targetEndDate = nil
        stopTickTimer()

        // Fail-safe: disable domain blocking while paused
        blockerClient.clearBlock()
    }

    func reset() {
        phaseAlertController.dismiss()
        isRunning = false
        hasStartedSession = false
        targetEndDate = nil
        stopTickTimer()
        remainingSeconds = totalPhaseDuration
        lastDisplayedSecond = Int(ceil(remainingSeconds))

        // Fail-safe: disable domain blocking on reset
        blockerClient.clearBlock()
    }

    func skipPhase() {
        phaseAlertController.dismiss()
        let wasRunning = isRunning
        stopTickTimer()
        isRunning = false
        targetEndDate = nil

        let next = computeNextPhase(afterCompleting: false)
        currentPhase = next
        hasStartedSession = false
        remainingSeconds = settings.duration(for: next)
        lastDisplayedSecond = Int(ceil(remainingSeconds))

        if next.isBreak {
            blockerClient.clearBlock()
        }

        if settings.transitionSoundsEnabled {
            soundManager.playTransition()
        }

        if wasRunning {
            startOrResume()
        }
    }

    func selectPhase(_ phase: PomodoroPhase) {
        phaseAlertController.dismiss()
        stopTickTimer()
        isRunning = false
        hasStartedSession = false
        targetEndDate = nil
        currentPhase = phase
        remainingSeconds = settings.duration(for: phase)
        lastDisplayedSecond = Int(ceil(remainingSeconds))
        blockerClient.clearBlock()
    }

    // MARK: - Domain Management

    @discardableResult
    func addDomain(from rawInput: String) -> Bool {
        guard let normalized = DomainValidator.normalize(rawInput) else {
            return false
        }
        guard !blockedDomains.contains(where: { $0.domain == normalized }) else {
            return true
        }
        blockedDomains.append(BlockedDomain(domain: normalized, isEnabled: true))
        return true
    }

    func toggleDomain(_ item: BlockedDomain) {
        guard let idx = blockedDomains.firstIndex(where: { $0.id == item.id }) else { return }
        blockedDomains[idx].isEnabled.toggle()
    }

    func removeDomain(_ item: BlockedDomain) {
        blockedDomains.removeAll { $0.id == item.id }
    }

    func toggleMute() {
        settings.isMuted.toggle()
    }

    func triggerTestNotification() {
        let simulatedCompleted: PomodoroPhase = currentPhase == .focus ? .focus : .shortBreak
        let simulatedNext: PomodoroPhase = simulatedCompleted == .focus ? .shortBreak : .focus

        if !settings.isMuted {
            soundManager.playBreakChime()
        }
        if settings.systemNotificationsEnabled {
            notificationManager.sendPhaseCompletedNotification(
                completedPhase: simulatedCompleted,
                nextPhase: simulatedNext,
                isTest: true
            )
        }
        if settings.floatingAlertEnabled {
            phaseAlertController.showAlert(
                completedPhase: simulatedCompleted,
                nextPhase: simulatedNext,
                nextDuration: settings.duration(for: simulatedNext),
                isTest: true,
                onStartNext: {}
            )
        }
    }

    // MARK: - Private Timer & Sync

    private func startTickTimer() {
        stopTickTimer()
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.reconcileTimerWithTargetDate()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        tickTimer = timer
    }

    private func stopTickTimer() {
        tickTimer?.invalidate()
        tickTimer = nil
    }

    private func reconcileTimerWithTargetDate() {
        guard isRunning, let endDate = targetEndDate else { return }
        let remaining = endDate.timeIntervalSinceNow

        if remaining <= 0 {
            completeCurrentPhase()
            return
        }

        remainingSeconds = remaining
        let currentSecond = Int(ceil(remaining))
        if currentSecond != lastDisplayedSecond {
            lastDisplayedSecond = currentSecond
            if settings.tickTockEnabled && currentPhase == .focus {
                soundManager.playTick()
            }
        }
    }

    private func completeCurrentPhase() {
        stopTickTimer()
        isRunning = false
        hasStartedSession = false
        targetEndDate = nil

        let finishedPhase = currentPhase
        if finishedPhase == .focus {
            completedFocusCycles += 1
        }

        let nextPhase = computeNextPhase(afterCompleting: true)

        if finishedPhase == .focus {
            blockerClient.clearBlock()
            soundManager.playBreakChime()
        } else if settings.transitionSoundsEnabled {
            soundManager.playTransition()
        }

        if settings.systemNotificationsEnabled {
            notificationManager.sendPhaseCompletedNotification(
                completedPhase: finishedPhase,
                nextPhase: nextPhase
            )
        }

        currentPhase = nextPhase
        remainingSeconds = settings.duration(for: nextPhase)
        lastDisplayedSecond = Int(ceil(remainingSeconds))

        if settings.floatingAlertEnabled {
            phaseAlertController.showAlert(
                completedPhase: finishedPhase,
                nextPhase: nextPhase,
                nextDuration: remainingSeconds,
                onStartNext: { [weak self] in
                    self?.startOrResume()
                }
            )
        }
    }

    private func computeNextPhase(afterCompleting: Bool) -> PomodoroPhase {
        switch currentPhase {
        case .focus:
            let cycleInterval = max(1, settings.cyclesBeforeLongBreak)
            let effectiveCount = afterCompleting ? completedFocusCycles : (completedFocusCycles + 1)
            if effectiveCount > 0 && effectiveCount % cycleInterval == 0 {
                return .longBreak
            }
            return .shortBreak
        case .shortBreak, .longBreak:
            return .focus
        }
    }

    private func syncBlockerStateIfNeeded() {
        if isRunning && currentPhase == .focus {
            blockerClient.applyBlock(domains: activeBlockedDomainStrings)
        }
    }

    // MARK: - Persistence

    private func saveSettings() {
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: Self.settingsKey)
        }
    }

    private static func loadSettings() -> PomodoroSettings {
        guard let data = UserDefaults.standard.data(forKey: settingsKey),
              let decoded = try? JSONDecoder().decode(PomodoroSettings.self, from: data) else {
            return PomodoroSettings()
        }
        return decoded
    }

    private func saveDomains() {
        if let data = try? JSONEncoder().encode(blockedDomains) {
            UserDefaults.standard.set(data, forKey: Self.domainsKey)
        }
    }

    private static func loadDomains() -> [BlockedDomain] {
        guard let data = UserDefaults.standard.data(forKey: domainsKey),
              let decoded = try? JSONDecoder().decode([BlockedDomain].self, from: data) else {
            return []
        }
        return decoded
    }
}
