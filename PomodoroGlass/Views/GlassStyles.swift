import AppKit
import SwiftUI

struct VisualEffectBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.isEmphasized = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}

struct GlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 14
    var strokeOpacity: Double = 0.15

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.white.opacity(strokeOpacity), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 14, strokeOpacity: Double = 0.15) -> some View {
        modifier(GlassCardModifier(cornerRadius: cornerRadius, strokeOpacity: strokeOpacity))
    }
}

extension PomodoroPhase {
    var accentColor: Color {
        switch self {
        case .focus:
            return Color(red: 0.36, green: 0.72, blue: 1.0)
        case .shortBreak:
            return Color(red: 0.34, green: 0.85, blue: 0.65)
        case .longBreak:
            return Color(red: 0.62, green: 0.56, blue: 1.0)
        }
    }

    var symbolName: String {
        switch self {
        case .focus:
            return "scope"
        case .shortBreak:
            return "cup.and.saucer.fill"
        case .longBreak:
            return "sparkles"
        }
    }
}
