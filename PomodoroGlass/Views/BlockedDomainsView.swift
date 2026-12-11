import SwiftUI

struct BlockedDomainsView: View {
    @Bindable var manager: PomodoroManager
    @State private var domainInput: String = ""
    @State private var showInvalidAlert: Bool = false

    var body: some View {
        VStack(spacing: 12) {
            // Header + active badge
            HStack {
                Text("Dominios bloqueados")
                    .font(.system(size: 13, weight: .semibold))

                Spacer()

                statusBadge
            }

            // Input bar
            HStack(spacing: 8) {
                TextField("ej. youtube.com o URL completa", text: $domainInput)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.white.opacity(0.08))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(
                                showInvalidAlert ? Color.red.opacity(0.7) : Color.white.opacity(0.15),
                                lineWidth: 1
                            )
                    )
                    .onSubmit {
                        submitDomain()
                    }
                    .onChange(of: domainInput) { _, _ in
                        if showInvalidAlert {
                            showInvalidAlert = false
                        }
                    }

                Button {
                    submitDomain()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 32, height: 30)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(PomodoroPhase.focus.accentColor.opacity(0.28))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(PomodoroPhase.focus.accentColor.opacity(0.5), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .disabled(domainInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if showInvalidAlert {
                Text("Ingresa un dominio válido (ej. youtube.com o x.com)")
                    .font(.system(size: 11))
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if !manager.blockerClient.serviceState.isReady {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.yellow)
                        Text("El servicio de bloqueo requiere autorización única.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        Spacer()
                    }

                    Button {
                        manager.blockerClient.installOrRepairDaemon()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "lock.shield.fill")
                                .font(.system(size: 11))
                            Text("Autorizar servicio de bloqueo")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.yellow.opacity(0.20))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(Color.yellow.opacity(0.45), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
                .padding(9)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.yellow.opacity(0.08))
                )
            }

            // List of domains
            if manager.blockedDomains.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "shield.slash")
                        .font(.system(size: 24))
                        .foregroundStyle(.secondary.opacity(0.6))
                    Text("No hay dominios en la lista")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text("Pega cualquier URL; se normalizará automáticamente al dominio base.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary.opacity(0.8))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 26)
            } else {
                ViewThatFits(in: .vertical) {
                    VStack(spacing: 6) {
                        ForEach(manager.blockedDomains) { item in
                            domainRow(item)
                        }
                    }

                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(manager.blockedDomains) { item in
                                domainRow(item)
                            }
                        }
                    }
                    .frame(height: 190)
                }
            }
        }
        .padding(14)
        .glassCard(cornerRadius: 16)
    }

    private var statusBadge: some View {
        let isActive = manager.blockerClient.isBlockActive
        return HStack(spacing: 5) {
            Circle()
                .fill(isActive ? Color.green : Color.secondary.opacity(0.5))
                .frame(width: 6, height: 6)
            Text(isActive ? "Bloqueo activo" : "Inactivo")
                .font(.system(size: 10, weight: .semibold))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill(isActive ? Color.green.opacity(0.18) : Color.white.opacity(0.08))
        )
        .overlay(
            Capsule()
                .strokeBorder(isActive ? Color.green.opacity(0.45) : Color.white.opacity(0.14), lineWidth: 1)
        )
    }

    private func domainRow(_ item: BlockedDomain) -> some View {
        HStack(spacing: 8) {
            Toggle("", isOn: Binding(
                get: { item.isEnabled },
                set: { _ in manager.toggleDomain(item) }
            ))
            .toggleStyle(.switch)
            .controlSize(.mini)
            .labelsHidden()

            Text(item.domain)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(item.isEnabled ? .primary : .secondary)
                .lineLimit(1)

            Spacer()

            Button {
                manager.removeDomain(item)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .help("Eliminar dominio")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(0.06))
        )
    }

    private func submitDomain() {
        let trimmed = domainInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if manager.addDomain(from: trimmed) {
            domainInput = ""
            showInvalidAlert = false
        } else {
            showInvalidAlert = true
        }
    }
}
