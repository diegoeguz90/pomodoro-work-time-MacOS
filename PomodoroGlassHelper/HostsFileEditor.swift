import Foundation
import Darwin

enum HostsFileError: LocalizedError {
    case invalidDomain(String)
    case readFailed(Error)
    case writeFailed(Error)
    case permissionFailed(Int32)
    case replaceFailed(Int32)

    var errorDescription: String? {
        switch self {
        case .invalidDomain(let domain):
            return "Dominio inválido rechazado: \(domain)"
        case .readFailed(let err):
            return "No se pudo leer /etc/hosts: \(err.localizedDescription)"
        case .writeFailed(let err):
            return "No se pudo escribir archivo temporal de hosts: \(err.localizedDescription)"
        case .permissionFailed(let code):
            return "No se pudieron asignar permisos 0644 (errno \(code))"
        case .replaceFailed(let code):
            return "No se pudo reemplazar /etc/hosts atómicamente (errno \(code))"
        }
    }
}

struct HostsFileEditor {
    let hostsPath: String
    let shouldFlushDNS: Bool

    init(
        hostsPath: String = BlockerConstants.hostsFilePath,
        shouldFlushDNS: Bool = true
    ) {
        self.hostsPath = hostsPath
        self.shouldFlushDNS = shouldFlushDNS
    }

    func applyBlock(domains: [String]) throws {
        var sanitized: [String] = []
        var seen = Set<String>()

        for raw in domains {
            let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard DomainValidator.isValidDomain(normalized) else {
                throw HostsFileError.invalidDomain(raw)
            }
            if seen.insert(normalized).inserted {
                sanitized.append(normalized)
            }
        }

        let currentContent = try readHostsFile()
        let cleanedContent = removingManagedBlock(from: currentContent)

        let finalContent: String
        if sanitized.isEmpty {
            finalContent = cleanedContent
        } else {
            let block = buildManagedBlock(for: sanitized)
            if cleanedContent.isEmpty {
                finalContent = block + "\n"
            } else if cleanedContent.hasSuffix("\n") {
                finalContent = cleanedContent + "\n" + block + "\n"
            } else {
                finalContent = cleanedContent + "\n\n" + block + "\n"
            }
        }

        try writeAtomically(content: finalContent)
        if shouldFlushDNS {
            flushDNSCache()
        }
    }

    func clearBlock() throws {
        let currentContent = try readHostsFile()
        let cleanedContent = removingManagedBlock(from: currentContent)

        if cleanedContent != currentContent {
            try writeAtomically(content: cleanedContent)
            if shouldFlushDNS {
                flushDNSCache()
            }
        }
    }

    func removingManagedBlock(from content: String) -> String {
        let lines = content.components(separatedBy: .newlines)
        var result: [String] = []
        var insideBlock = false

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed == BlockerConstants.beginMarker {
                insideBlock = true
                continue
            }
            if trimmed == BlockerConstants.endMarker {
                insideBlock = false
                continue
            }
            if !insideBlock {
                result.append(line)
            }
        }

        // Trim extra trailing blank lines introduced when removing our block,
        // while preserving a single trailing newline if the file had content.
        while result.last?.isEmpty == true && result.dropLast().last?.isEmpty == true {
            result.removeLast()
        }

        return result.joined(separator: "\n")
    }

    func buildManagedBlock(for domains: [String]) -> String {
        var lines: [String] = [BlockerConstants.beginMarker]
        for domain in domains {
            lines.append("127.0.0.1 \(domain)")
            if !domain.hasPrefix("www.") {
                lines.append("127.0.0.1 www.\(domain)")
            }
            lines.append("::1 \(domain)")
            if !domain.hasPrefix("www.") {
                lines.append("::1 www.\(domain)")
            }
        }
        lines.append(BlockerConstants.endMarker)
        return lines.joined(separator: "\n")
    }

    private func readHostsFile() throws -> String {
        do {
            return try String(contentsOfFile: hostsPath, encoding: .utf8)
        } catch {
            throw HostsFileError.readFailed(error)
        }
    }

    private func writeAtomically(content: String) throws {
        let targetURL = URL(fileURLWithPath: hostsPath)
        let parentDir = targetURL.deletingLastPathComponent()
        let tempURL = parentDir.appendingPathComponent(".pomodoroglass.hosts.\(UUID().uuidString).tmp")

        do {
            try content.write(to: tempURL, atomically: false, encoding: .utf8)
        } catch {
            try? FileManager.default.removeItem(at: tempURL)
            throw HostsFileError.writeFailed(error)
        }

        if chmod(tempURL.path, 0o644) != 0 {
            let err = errno
            try? FileManager.default.removeItem(at: tempURL)
            throw HostsFileError.permissionFailed(err)
        }

        if rename(tempURL.path, hostsPath) != 0 {
            let err = errno
            try? FileManager.default.removeItem(at: tempURL)
            throw HostsFileError.replaceFailed(err)
        }
    }

    private func flushDNSCache() {
        runUtility(path: "/usr/bin/dscacheutil", arguments: ["-flushcache"])
        runUtility(path: "/usr/bin/killall", arguments: ["-HUP", "mDNSResponder"])
    }

    private func runUtility(path: String, arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
        process.waitUntilExit()
    }
}
