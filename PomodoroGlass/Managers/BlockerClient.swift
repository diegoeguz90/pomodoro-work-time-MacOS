import AppKit
import Foundation
import Observation
import ServiceManagement

enum HelperServiceState: Equatable {
    case unknown
    case notRegistered
    case requiresApproval
    case enabled
    case notFound

    var label: String {
        switch self {
        case .unknown:
            return "Verificando..."
        case .notRegistered:
            return "No instalado"
        case .requiresApproval:
            return "Requiere aprobación en Ajustes"
        case .enabled:
            return "Activo en segundo plano"
        case .notFound:
            return "Helper no encontrado en el bundle"
        }
    }

    var isReady: Bool {
        self == .enabled
    }
}

@MainActor
@Observable
final class BlockerClient {
    var serviceState: HelperServiceState = .unknown
    var isHelperReachable: Bool = false
    var isBlockActive: Bool = false
    var lastError: String?

    private let daemonService = SMAppService.daemon(plistName: BlockerConstants.helperDaemonPlistName)
    private var connection: NSXPCConnection?

    private nonisolated static let systemDaemonPlistPath = "/Library/LaunchDaemons/\(BlockerConstants.helperDaemonPlistName)"

    private nonisolated static var isSystemDaemonPlistInstalled: Bool {
        FileManager.default.fileExists(atPath: systemDaemonPlistPath)
    }

    private var helperExecutablePath: String {
        let bundled = Bundle.main.bundleURL
            .appendingPathComponent("Contents/Library/LaunchDaemons/com.pomodoroglass.helper")
            .path
        if FileManager.default.fileExists(atPath: bundled) {
            return bundled
        }
        return "/Applications/PomodoroGlass.app/Contents/Library/LaunchDaemons/com.pomodoroglass.helper"
    }

    init() {
        refreshServiceStatus()
    }

    func refreshServiceStatus() {
        if Self.isSystemDaemonPlistInstalled {
            serviceState = .enabled
            pingHelper()
            return
        }

        switch daemonService.status {
        case .notRegistered:
            serviceState = .notRegistered
        case .enabled:
            serviceState = .enabled
        case .requiresApproval:
            serviceState = .requiresApproval
        case .notFound:
            serviceState = .notFound
        @unknown default:
            serviceState = .unknown
        }

        if serviceState == .enabled {
            pingHelper()
        } else {
            isHelperReachable = false
        }
    }

    func installOrRepairDaemon() {
        lastError = nil

        // 1. Try SMAppService first (works when signed with Apple Developer ID).
        if !Self.isSystemDaemonPlistInstalled {
            do {
                try daemonService.register()
                if daemonService.status == .enabled {
                    refreshServiceStatus()
                    return
                }
                if daemonService.status == .requiresApproval {
                    serviceState = .requiresApproval
                    SMAppService.openSystemSettingsLoginItems()
                    return
                }
            } catch {
                // Ad-hoc signed builds cannot use SMAppService.daemon; fall through to
                // one-time privileged LaunchDaemon installation via native macOS prompt.
            }
        }

        // 2. Fallback: install LaunchDaemon plist into /Library/LaunchDaemons via
        // macOS native administrator authorization prompt (one-time only).
        installSystemLaunchDaemonWithAdminPrompt()
    }

    func openLoginItemsSettings() {
        if Self.isSystemDaemonPlistInstalled {
            pingHelper()
            return
        }
        installOrRepairDaemon()
    }

    private func installSystemLaunchDaemonWithAdminPrompt() {
        let executablePath = helperExecutablePath
        guard FileManager.default.fileExists(atPath: executablePath) else {
            lastError = "No se encontró el binario del helper en \(executablePath)"
            serviceState = .notFound
            return
        }

        let plistContent = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Label</key>
            <string>\(BlockerConstants.helperMachServiceName)</string>
            <key>ProgramArguments</key>
            <array>
                <string>\(executablePath)</string>
            </array>
            <key>MachServices</key>
            <dict>
                <key>\(BlockerConstants.helperMachServiceName)</key>
                <true/>
            </dict>
        </dict>
        </plist>
        """

        let tempPlist = FileManager.default.temporaryDirectory
            .appendingPathComponent("com.pomodoroglass.helper.\(UUID().uuidString).plist")

        do {
            try plistContent.write(to: tempPlist, atomically: true, encoding: .utf8)
        } catch {
            lastError = "No se pudo preparar el plist temporal: \(error.localizedDescription)"
            return
        }

        defer {
            try? FileManager.default.removeItem(at: tempPlist)
        }

        let destPlist = Self.systemDaemonPlistPath
        let shellCommand = [
            "mkdir -p /Library/LaunchDaemons",
            "cp '\(tempPlist.path)' '\(destPlist)'",
            "chown root:wheel '\(destPlist)'",
            "chmod 644 '\(destPlist)'",
            "launchctl bootout system/\(BlockerConstants.helperMachServiceName) 2>/dev/null || true",
            "launchctl bootstrap system '\(destPlist)'"
        ].joined(separator: " && ")

        let escapedCommand = shellCommand
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")

        let appleScriptSource = "do shell script \"\(escapedCommand)\" with administrator privileges"

        var errorInfo: NSDictionary?
        if let script = NSAppleScript(source: appleScriptSource) {
            script.executeAndReturnError(&errorInfo)
        }

        if let errorInfo {
            let msg = (errorInfo[NSAppleScript.errorMessage] as? String) ?? "Autorización cancelada o fallida"
            lastError = msg
        } else {
            lastError = nil
            connection?.invalidate()
            connection = nil
        }

        refreshServiceStatus()
    }

    func pingHelper() {
        guard let proxy = makeProxy() else {
            isHelperReachable = false
            return
        }

        proxy.ping { [weak self] ok, message in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isHelperReachable = ok
                if ok {
                    self.serviceState = .enabled
                } else if let message {
                    self.lastError = message
                }
            }
        }
    }

    func applyBlock(domains: [String]) {
        guard !domains.isEmpty else {
            clearBlock()
            return
        }

        guard serviceState == .enabled || Self.isSystemDaemonPlistInstalled else {
            isBlockActive = false
            lastError = "Servicio no autorizado. Pulsa 'Autorizar servicio' para activarlo."
            return
        }

        guard let proxy = makeProxy() else {
            isBlockActive = false
            lastError = "No se pudo conectar con el servicio de bloqueo."
            return
        }

        proxy.applyBlock(domains: domains) { [weak self] success, errorMsg in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isBlockActive = success
                self.isHelperReachable = success || errorMsg != nil
                self.lastError = success ? nil : (errorMsg ?? "Error al aplicar bloqueo")
            }
        }
    }

    func clearBlock() {
        guard serviceState == .enabled || Self.isSystemDaemonPlistInstalled else {
            isBlockActive = false
            return
        }

        guard let proxy = makeProxy() else {
            isBlockActive = false
            return
        }

        proxy.clearBlock { [weak self] success, errorMsg in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if success {
                    self.isBlockActive = false
                    self.lastError = nil
                } else {
                    self.lastError = errorMsg
                }
            }
        }
    }

    /// Synchronous best-effort cleanup for `applicationWillTerminate`.
    nonisolated func clearBlockSynchronouslyOnExit() {
        let service = SMAppService.daemon(plistName: BlockerConstants.helperDaemonPlistName)
        guard service.status == .enabled || Self.isSystemDaemonPlistInstalled else { return }

        let conn = NSXPCConnection(
            machServiceName: BlockerConstants.helperMachServiceName,
            options: .privileged
        )
        conn.remoteObjectInterface = NSXPCInterface(with: BlockerXPCProtocol.self)
        conn.resume()

        let semaphore = DispatchSemaphore(value: 0)
        if let proxy = conn.remoteObjectProxyWithErrorHandler({ _ in
            semaphore.signal()
        }) as? BlockerXPCProtocol {
            proxy.clearBlock { _, _ in
                semaphore.signal()
            }
        } else {
            semaphore.signal()
        }

        _ = semaphore.wait(timeout: .now() + 1.5)
        conn.invalidate()
    }

    private func makeProxy() -> BlockerXPCProtocol? {
        if connection == nil {
            let conn = NSXPCConnection(
                machServiceName: BlockerConstants.helperMachServiceName,
                options: .privileged
            )
            conn.remoteObjectInterface = NSXPCInterface(with: BlockerXPCProtocol.self)
            conn.invalidationHandler = { [weak self] in
                Task { @MainActor [weak self] in
                    self?.connection = nil
                    self?.isHelperReachable = false
                }
            }
            conn.interruptionHandler = { [weak self] in
                Task { @MainActor [weak self] in
                    self?.isHelperReachable = false
                }
            }
            conn.resume()
            connection = conn
        }

        return connection?.remoteObjectProxyWithErrorHandler { [weak self] error in
            Task { @MainActor [weak self] in
                self?.isHelperReachable = false
                self?.lastError = "Error XPC: \(error.localizedDescription)"
            }
        } as? BlockerXPCProtocol
    }
}
