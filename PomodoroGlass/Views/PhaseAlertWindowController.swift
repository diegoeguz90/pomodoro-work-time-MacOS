import AppKit
import SwiftUI

@MainActor
final class PhaseAlertWindowController {
    private var panel: NSPanel?
    private var dismissTimer: Timer?
    private var isHovering = false

    func showAlert(
        completedPhase: PomodoroPhase,
        nextPhase: PomodoroPhase,
        nextDuration: TimeInterval,
        isTest: Bool = false,
        onStartNext: @escaping () -> Void
    ) {
        dismiss()

        let view = PhaseAlertView(
            completedPhase: completedPhase,
            nextPhase: nextPhase,
            nextDuration: nextDuration,
            isTest: isTest,
            onStartNext: { [weak self] in
                self?.dismiss()
                onStartNext()
            },
            onDismiss: { [weak self] in
                self?.dismiss()
            },
            onHoverChanged: { [weak self] hovering in
                self?.isHovering = hovering
            }
        )

        let hostingView = NSHostingView(rootView: view)
        let targetSize = hostingView.fittingSize
        hostingView.frame = NSRect(origin: .zero, size: targetSize)

        let newPanel = NSPanel(
            contentRect: NSRect(origin: .zero, size: targetSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        newPanel.isFloatingPanel = true
        newPanel.level = .floating
        newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        newPanel.isOpaque = false
        newPanel.backgroundColor = .clear
        newPanel.hasShadow = true
        newPanel.hidesOnDeactivate = false
        newPanel.contentView = hostingView

        if let screen = NSScreen.main ?? NSScreen.screens.first {
            let frame = screen.visibleFrame
            let x = frame.midX - (targetSize.width / 2)
            let finalY = frame.maxY - targetSize.height - 18
            newPanel.setFrameOrigin(NSPoint(x: x, y: finalY + 14))
            newPanel.alphaValue = 0
            newPanel.orderFrontRegardless()

            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.28
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                newPanel.animator().alphaValue = 1
                newPanel.animator().setFrameOrigin(NSPoint(x: x, y: finalY))
            }
        } else {
            newPanel.center()
            newPanel.orderFrontRegardless()
        }

        panel = newPanel
        scheduleAutoDismiss(after: 16)
    }

    func dismiss() {
        dismissTimer?.invalidate()
        dismissTimer = nil
        isHovering = false

        guard let existingPanel = panel else { return }
        panel = nil

        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            existingPanel.animator().alphaValue = 0
        }, completionHandler: {
            existingPanel.orderOut(nil)
        })
    }

    private func scheduleAutoDismiss(after seconds: TimeInterval) {
        dismissTimer?.invalidate()
        var remaining = seconds
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.isHovering { return }
                remaining -= 0.5
                if remaining <= 0 {
                    self.dismiss()
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        dismissTimer = timer
    }
}

private struct PhaseAlertView: View {
    let completedPhase: PomodoroPhase
    let nextPhase: PomodoroPhase
    let nextDuration: TimeInterval
    let isTest: Bool
    let onStartNext: () -> Void
    let onDismiss: () -> Void
    let onHoverChanged: (Bool) -> Void

    private var titleText: String {
        let prefix = isTest ? "Prueba · " : ""
        switch completedPhase {
        case .focus:
            return "\(prefix)¡Bloque de enfoque completado!"
        case .shortBreak, .longBreak:
            return "\(prefix)\(completedPhase.title) terminado"
        }
    }

    private var subtitleText: String {
        let minutes = max(1, Int(round(nextDuration / 60)))
        switch completedPhase {
        case .focus:
            return "Dominios desbloqueados. Siguiente: \(nextPhase.title) (\(minutes) min)."
        case .shortBreak, .longBreak:
            return "Listo para iniciar \(nextPhase.title.lowercased()) (\(minutes) min)."
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(nextPhase.accentColor.opacity(0.22))
                    .frame(width: 40, height: 40)
                    .overlay(
                        Circle()
                            .strokeBorder(nextPhase.accentColor.opacity(0.5), lineWidth: 1)
                    )

                Image(systemName: nextPhase.symbolName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(nextPhase.accentColor)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(titleText)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)

                Text(subtitleText)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 8)

            HStack(spacing: 6) {
                Button(action: onStartNext) {
                    Text("Iniciar \(nextPhase.title)")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(nextPhase.accentColor.opacity(0.28))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(nextPhase.accentColor.opacity(0.6), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)

                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Color.white.opacity(0.08))
                        )
                }
                .buttonStyle(.plain)
                .help("Cerrar")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(width: 430)
        .background(VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(nextPhase.accentColor.opacity(0.45), lineWidth: 1.2)
        )
        .onHover(perform: onHoverChanged)
    }
}
