import Foundation

enum PomodoroPhase: String, Codable, CaseIterable {
    case focus
    case shortBreak
    case longBreak

    var title: String {
        switch self {
        case .focus:
            return "Enfoque"
        case .shortBreak:
            return "Descanso corto"
        case .longBreak:
            return "Descanso largo"
        }
    }

    var isBreak: Bool {
        self != .focus
    }
}

struct BlockedDomain: Identifiable, Codable, Equatable, Hashable {
    let id: UUID
    var domain: String
    var isEnabled: Bool

    init(id: UUID = UUID(), domain: String, isEnabled: Bool = true) {
        self.id = id
        self.domain = domain
        self.isEnabled = isEnabled
    }
}

struct PomodoroSettings: Codable, Equatable {
    var focusMinutes: Int = 25
    var shortBreakMinutes: Int = 5
    var longBreakMinutes: Int = 15
    var cyclesBeforeLongBreak: Int = 4

    var soundVolume: Float = 0.7
    var isMuted: Bool = false
    var tickTockEnabled: Bool = false
    var transitionSoundsEnabled: Bool = true

    func duration(for phase: PomodoroPhase) -> TimeInterval {
        switch phase {
        case .focus:
            return TimeInterval(max(1, focusMinutes) * 60)
        case .shortBreak:
            return TimeInterval(max(1, shortBreakMinutes) * 60)
        case .longBreak:
            return TimeInterval(max(1, longBreakMinutes) * 60)
        }
    }
}
