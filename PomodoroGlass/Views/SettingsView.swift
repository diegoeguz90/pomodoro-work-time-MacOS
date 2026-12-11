import SwiftUI

struct SettingsView: View {
    @Bindable var manager: PomodoroManager
    @State private var browserStatusMessage: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                durationsCard
                soundCard
                daemonCard
            }
        }
        .frame(maxHeight: 330)
        .onAppear {
            manager.blockerClient.refreshServiceStatus()
        }
    }

    private var durationsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Duración y ciclos")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)

            stepperRow(title: "Enfoque", value: $manager.settings.focusMinutes, range: 1...120, unit: "min")
            stepperRow(title: "Descanso corto", value: $manager.settings.shortBreakMinutes, range: 1...60, unit: "min")
            stepperRow(title: "Descanso largo", value: $manager.settings.longBreakMinutes, range: 1...90, unit: "min")
            stepperRow(title: "Ciclos p/ descanso largo", value: $manager.settings.cyclesBeforeLongBreak, range: 1...10, unit: "")
        }
        .padding(12)
        .glassCard(cornerRadius: 14)
    }

    private var soundCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Sonidos")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    manager.toggleMute()
                } label: {
                    Image(systemName: manager.settings.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(manager.settings.isMuted ? .red : .primary)
                        .frame(width: 26, height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color.white.opacity(0.08))
                        )
                }
                .buttonStyle(.plain)
                .help(manager.settings.isMuted ? "Activar sonido" : "Silenciar")
            }

            HStack(spacing: 8) {
                Image(systemName: "speaker.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                Slider(value: $manager.settings.soundVolume, in: 0...1)
                    .controlSize(.small)
                    .disabled(manager.settings.isMuted)
                Image(systemName: "speaker.wave.3.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }

            Toggle("Tick-tock sutil en enfoque", isOn: $manager.settings.tickTockEnabled)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .font(.system(size: 12))

            Toggle("Sonidos de transición", isOn: $manager.settings.transitionSoundsEnabled)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .font(.system(size: 12))

            Button {
                manager.soundManager.playBreakChime()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "bell.and.waves.left.and.right.fill")
                        .font(.system(size: 10))
                    Text("Probar alarma de descanso")
                        .font(.system(size: 11, weight: .medium))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                )
            }
            .buttonStyle(.plain)
            .disabled(manager.settings.isMuted)
        }
        .padding(12)
        .glassCard(cornerRadius: 14)
    }

    private var daemonCard: some View {
        let state = manager.blockerClient.serviceState

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Servicio de bloqueo (/etc/hosts)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    manager.blockerClient.refreshServiceStatus()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Actualizar estado")
            }

            HStack(spacing: 6) {
                Circle()
                    .fill(statusColor(for: state))
                    .frame(width: 8, height: 8)
                Text(state.label)
                    .font(.system(size: 12, weight: .medium))
                Spacer()
            }

            if let error = manager.blockerClient.lastError {
                Text(error)
                    .font(.system(size: 10))
                    .foregroundStyle(.red)
                    .lineLimit(3)
            }

            VStack(spacing: 6) {
                HStack(spacing: 8) {
                    if state != .enabled {
                        Button {
                            manager.blockerClient.installOrRepairDaemon()
                        } label: {
                            Text("Instalar / Autorizar servicio")
                                .font(.system(size: 11, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(PomodoroPhase.focus.accentColor.opacity(0.25))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .strokeBorder(PomodoroPhase.focus.accentColor.opacity(0.45), lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button {
                            manager.blockerClient.pingHelper()
                        } label: {
                            Text(manager.blockerClient.isHelperReachable ? "Conexión XPC OK" : "Verificar XPC")
                                .font(.system(size: 11, weight: .medium))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(Color.white.opacity(0.08))
                                )
                        }
                        .buttonStyle(.plain)

                        Button {
                            manager.blockerClient.installOrRepairDaemon()
                        } label: {
                            Text("Reparar")
                                .font(.system(size: 11, weight: .medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(Color.white.opacity(0.08))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }

                Button {
                    manager.blockerClient.openLoginItemsSettings()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 10))
                        Text("Abrir Ajustes (Ítems de inicio)")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Color.white.opacity(0.08))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)

                Button {
                    let res = BrowserConfigManager.disableSecureDNSInBrowsers()
                    if res.updatedBrowsers.isEmpty {
                        browserStatusMessage = "No se detectaron navegadores Chromium instalados."
                    } else if res.runningBrowsersToRestart.isEmpty {
                        browserStatusMessage = "DNS seguro desactivado en: \(res.updatedBrowsers.joined(separator: ", "))."
                    } else {
                        browserStatusMessage = "Listo en \(res.updatedBrowsers.joined(separator: ", ")). Reinicia: \(res.runningBrowsersToRestart.joined(separator: ", "))."
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "network.slash")
                            .font(.system(size: 10))
                        Text("Desactivar DNS seguro en navegadores")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Color.white.opacity(0.08))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)

                if let browserStatusMessage {
                    Text(browserStatusMessage)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(12)
        .glassCard(cornerRadius: 14)
    }

    private func stepperRow(title: String, value: Binding<Int>, range: ClosedRange<Int>, unit: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 12))
            Spacer()
            HStack(spacing: 6) {
                Text(unit.isEmpty ? "\(value.wrappedValue)" : "\(value.wrappedValue) \(unit)")
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
                    .frame(minWidth: 44, alignment: .trailing)

                Stepper("", value: value, in: range)
                    .labelsHidden()
                    .controlSize(.small)
            }
        }
    }

    private func statusColor(for state: HelperServiceState) -> Color {
        switch state {
        case .enabled:
            return .green
        case .requiresApproval:
            return .yellow
        case .notRegistered, .notFound:
            return .orange
        case .unknown:
            return .gray
        }
    }
}
