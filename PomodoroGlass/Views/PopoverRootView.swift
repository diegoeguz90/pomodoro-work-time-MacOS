import AppKit
import SwiftUI

enum PopoverTab: String, CaseIterable, Identifiable {
    case timer = "Temporizador"
    case domains = "Dominios"
    case settings = "Ajustes"

    var id: String { rawValue }

    var symbolName: String {
        switch self {
        case .timer:
            return "timer"
        case .domains:
            return "shield.lefthalf.filled"
        case .settings:
            return "slider.horizontal.3"
        }
    }
}

struct PopoverRootView: View {
    @Bindable var manager: PomodoroManager
    @State private var selectedTab: PopoverTab = .timer

    var body: some View {
        VStack(spacing: 12) {
            // Top bar with tab switcher & quit action
            HStack(spacing: 6) {
                HStack(spacing: 2) {
                    ForEach(PopoverTab.allCases) { tab in
                        Button {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                selectedTab = tab
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: tab.symbolName)
                                    .font(.system(size: 11, weight: .medium))
                                Text(tab.rawValue)
                                    .font(.system(size: 11, weight: selectedTab == tab ? .semibold : .medium))
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background {
                                if selectedTab == tab {
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(Color.white.opacity(0.16))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                .strokeBorder(Color.white.opacity(0.20), lineWidth: 1)
                                        )
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(selectedTab == tab ? .primary : .secondary)
                    }
                }
                .padding(3)
                .glassCard(cornerRadius: 12, strokeOpacity: 0.12)

                Spacer(minLength: 4)

                Button {
                    NSApplication.shared.terminate(nil)
                } label: {
                    Image(systemName: "power")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .glassCard(cornerRadius: 9, strokeOpacity: 0.12)
                }
                .buttonStyle(.plain)
                .help("Salir de Pomodoro Glass")
            }

            // Active view
            switch selectedTab {
            case .timer:
                TimerView(manager: manager)
            case .domains:
                BlockedDomainsView(manager: manager)
            case .settings:
                SettingsView(manager: manager)
            }
        }
        .padding(14)
        .frame(width: 344)
        .background(VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.15), lineWidth: 1)
                .allowsHitTesting(false)
        )
    }
}
