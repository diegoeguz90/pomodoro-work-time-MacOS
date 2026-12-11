import Foundation

final class HelperService: NSObject, BlockerXPCProtocol {
    private let editor = HostsFileEditor()
    private let pfBlocker = PacketFilterBlocker()
    private let queue = DispatchQueue(label: "com.pomodoroglass.helper.hosts", qos: .userInitiated)

    func ping(reply: @escaping (Bool, String?) -> Void) {
        reply(true, "PomodoroGlassHelper activo (UID \(getuid()))")
    }

    func applyBlock(domains: [String], reply: @escaping (Bool, String?) -> Void) {
        queue.async {
            do {
                let sanitized = try self.sanitize(domains: domains)
                if sanitized.isEmpty {
                    self.pfBlocker.clearBlock()
                    try self.editor.clearBlock()
                    reply(true, nil)
                    return
                }

                // Clear any existing /etc/hosts block first so getaddrinfo resolves
                // the real external IPs before re-applying the hosts block.
                try self.editor.clearBlock()
                let resolvedIPs = self.pfBlocker.resolveIPs(for: sanitized)

                try self.editor.applyBlock(domains: sanitized)
                self.pfBlocker.applyBlock(ips: resolvedIPs)
                reply(true, nil)
            } catch {
                reply(false, error.localizedDescription)
            }
        }
    }

    func clearBlock(reply: @escaping (Bool, String?) -> Void) {
        queue.async {
            do {
                self.pfBlocker.clearBlock()
                try self.editor.clearBlock()
                reply(true, nil)
            } catch {
                reply(false, error.localizedDescription)
            }
        }
    }

    private func sanitize(domains: [String]) throws -> [String] {
        var result: [String] = []
        var seen = Set<String>()
        for raw in domains {
            let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard DomainValidator.isValidDomain(normalized) else {
                throw HostsFileError.invalidDomain(raw)
            }
            if seen.insert(normalized).inserted {
                result.append(normalized)
            }
        }
        return result
    }
}

final class HelperDelegate: NSObject, NSXPCListenerDelegate {
    private let exportedService = HelperService()

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection newConnection: NSXPCConnection) -> Bool {
        newConnection.exportedInterface = NSXPCInterface(with: BlockerXPCProtocol.self)
        newConnection.exportedObject = exportedService
        newConnection.resume()
        return true
    }
}
