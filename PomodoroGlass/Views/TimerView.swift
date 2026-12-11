import SwiftUI

struct TimerView: View {
    @Bindable var manager: PomodoroManager

    var body: some View {
        VStack(spacing: 16) {
            // Phase selector pills
            HStack(spacing: 6) {
                ForEach(PomodoroPhase.allCases, id: \.self) { phase in
                    Button {
                        manager.selectPhase(phase)
                    } label: {
                        Text(phase.title)
                            .font(.system(size: 11, weight: manager.currentPhase == phase ? .semibold : .medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background {
                                if manager.currentPhase == phase {
                                    Capsule()
                                        .fill(phase.accentColor.opacity(0.22))
                                        .overlay(
                                            Capsule()
                                                .strokeBorder(phase.accentColor.opacity(0.45), lineWidth: 1)
                                        )
                                } else {
                                    Capsule()
                                        .fill(Color.white.opacity(0.05))
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(manager.currentPhase == phase ? .primary : .secondary)
                }
            }

            // Circular Progress Ring
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.10), lineWidth: 10)

                Circle()
                    .trim(from: 0, to: manager.progress)
                    .stroke(
                        AngularGradient(
                            colors: [
                                manager.currentPhase.accentColor.opacity(0.7),
                                manager.currentPhase.accentColor
                            ],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 10, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.25), value: manager.progress)

                VStack(spacing: 4) {
                    Label(manager.currentPhase.title, systemImage: manager.currentPhase.symbolName)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(manager.currentPhase.accentColor)

                    Text(manager.formattedTime)
                        .font(.system(size: 40, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())

                    cycleIndicator
                }
            }
            .frame(width: 176, height: 176)
            .padding(.vertical, 4)

            // Controls
            HStack(spacing: 12) {
                Button {
                    manager.reset()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 38, height: 38)
                        .glassCard(cornerRadius: 12)
                }
                .buttonStyle(.plain)
                .help("Reiniciar")

                Button {
                    manager.toggleStartPause()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: manager.isRunning ? "pause.fill" : "play.fill")
                            .font(.system(size: 13, weight: .semibold))
                        Text(manager.isRunning ? "Pausar" : "Iniciar")
                            .font(.system(size: 14, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 38)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(manager.currentPhase.accentColor.opacity(0.28))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(manager.currentPhase.accentColor.opacity(0.55), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)

                Button {
                    manager.skipPhase()
                } label: {
                    Image(systemName: "forward.end.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 38, height: 38)
                        .glassCard(cornerRadius: 12)
                }
                .buttonStyle(.plain)
                .help("Saltar fase")
            }

            // Blocker status footer pill
            blockerStatusPill
        }
        .padding(14)
        .glassCard(cornerRadius: 16)
    }

    private var cycleIndicator: some View {
        let total = max(1, manager.settings.cyclesBeforeLongBreak)
        let currentInCycle = manager.completedFocusCycles % total
        return HStack(spacing: 5) {
            ForEach(0..<total, id: \.self) { idx in
                Circle()
                    .fill(idx < currentInCycle ? manager.currentPhase.accentColor : Color.white.opacity(0.18))
                    .frame(width: 6, height: 6)
            }
        }
        .padding(.top, 2)
    }

    private var blockerStatusPill: some View {
        let active = manager.blockerClient.isBlockActive
        let enabledCount = manager.activeBlockedDomainStrings.count
        let serviceReady = manager.blockerClient.serviceState.isReady

        return Group {
            if enabledCount > 0 && !serviceReady {
                Button {
                    manager.blockerClient.installOrRepairDaemon()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.yellow)
                        Text("Autorizar servicio de bloqueo")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "lock.shield")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Color.yellow.opacity(0.14))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(Color.yellow.opacity(0.35), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            } else {
                HStack(spacing: 6) {
                    Circle()
                        .fill(active ? Color.green : Color.secondary.opacity(0.5))
                        .frame(width: 7, height: 7)

                    if active {
                        Text("Bloqueo activo (\(enabledCount) dominio\(enabledCount == 1 ? "" : "s"))")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.primary)
                    } else if enabledCount > 0 {
                        Text("Bloqueo en espera · \(enabledCount) listo\(enabledCount == 1 ? "" : "s")")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Sin dominios configurados")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.white.opacity(0.05))
                )
            }
        }
    }
}
