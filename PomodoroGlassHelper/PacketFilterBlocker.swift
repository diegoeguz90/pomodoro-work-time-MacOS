import Darwin
import Foundation

struct PacketFilterBlocker {
    private static let anchorName = "com.pomodoroglass"
    private static let tableName = "pomodoroglass_blocked"
    private static let anchorFilePath = "/etc/pf.anchors/com.pomodoroglass"
    private static let pfConfPath = "/etc/pf.conf"
    private static let pfBeginMarker = "# BEGIN POMODORO_GLASS_PF"
    private static let pfEndMarker = "# END POMODORO_GLASS_PF"

    func resolveIPs(for domains: [String]) -> [String] {
        let hostsToResolve = DomainExpander.expandedHosts(for: domains)

        var ips = Set<String>(DomainExpander.knownCIDRs(for: domains))
        for host in hostsToResolve {
            var hints = addrinfo(
                ai_flags: 0,
                ai_family: AF_UNSPEC,
                ai_socktype: 0,
                ai_protocol: 0,
                ai_addrlen: 0,
                ai_canonname: nil,
                ai_addr: nil,
                ai_next: nil
            )
            var result: UnsafeMutablePointer<addrinfo>?
            let status = getaddrinfo(host, nil, &hints, &result)
            guard status == 0, let first = result else { continue }
            defer { freeaddrinfo(result) }

            var ptr: UnsafeMutablePointer<addrinfo>? = first
            while let info = ptr {
                if let addr = info.pointee.ai_addr {
                    var hostBuffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    let nameStatus = getnameinfo(
                        addr,
                        info.pointee.ai_addrlen,
                        &hostBuffer,
                        socklen_t(hostBuffer.count),
                        nil,
                        0,
                        NI_NUMERICHOST
                    )
                    if nameStatus == 0 {
                        let ip = String(cString: hostBuffer)
                        if !ip.isEmpty && !ip.hasPrefix("127.") && ip != "::1" && ip != "0.0.0.0" {
                            ips.insert(ip)
                        }
                    }
                }
                ptr = info.pointee.ai_next
            }
        }

        // Also query external DNS (1.1.1.1) for base domains so browsers using DoH
        // cannot bypass /etc/hosts with uncached or rotated edge IPs.
        for domain in domains {
            let clean = domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let targets = clean.hasPrefix("www.") ? [clean] : [clean, "www.\(clean)"]
            for host in targets {
                for recordType in ["A", "AAAA"] {
                    for ip in resolveWithDig(host: host, recordType: recordType) {
                        if !ip.hasPrefix("127.") && ip != "::1" && ip != "0.0.0.0" {
                            ips.insert(ip)
                        }
                    }
                }
            }
        }

        return Array(ips).sorted()
    }

    func applyBlock(ips: [String]) {
        guard !ips.isEmpty else {
            clearBlock()
            return
        }

        ensureAnchorConfigured()
        _ = runPFControl(["-E"])
        _ = runPFControl(["-a", Self.anchorName, "-f", Self.anchorFilePath])

        var replaceArgs = ["-a", Self.anchorName, "-t", Self.tableName, "-T", "replace"]
        replaceArgs.append(contentsOf: ips)
        _ = runPFControl(replaceArgs)

        // Terminate active TCP/QUIC states to blocked IPs so open tabs stop immediately.
        for ip in ips {
            if ip.contains(":") {
                _ = runPFControl(["-k", "::/0", "-k", ip])
                _ = runPFControl(["-k", ip, "-k", "::/0"])
            } else {
                _ = runPFControl(["-k", "0.0.0.0/0", "-k", ip])
                _ = runPFControl(["-k", ip, "-k", "0.0.0.0/0"])
            }
        }
    }

    func clearBlock() {
        guard FileManager.default.fileExists(atPath: Self.anchorFilePath) else { return }
        _ = runPFControl(["-a", Self.anchorName, "-t", Self.tableName, "-T", "flush"])
    }

    private func ensureAnchorConfigured() {
        let anchorRules = """
        table <\(Self.tableName)> persist
        block drop out quick from any to <\(Self.tableName)>
        block drop in quick from <\(Self.tableName)> to any
        """ + "\n"

        let existingAnchor = try? String(contentsOfFile: Self.anchorFilePath, encoding: .utf8)
        if existingAnchor != anchorRules {
            try? anchorRules.write(toFile: Self.anchorFilePath, atomically: true, encoding: .utf8)
            chmod(Self.anchorFilePath, 0o644)
        }

        guard let pfConf = try? String(contentsOfFile: Self.pfConfPath, encoding: .utf8) else {
            return
        }

        let expectedBlock = """
        \(Self.pfBeginMarker)
        anchor "\(Self.anchorName)"
        load anchor "\(Self.anchorName)" from "\(Self.anchorFilePath)"
        \(Self.pfEndMarker)
        """ + "\n"

        if !pfConf.contains(expectedBlock) {
            let cleanedLines = removeManagedPFBlock(from: pfConf)
            let separator = cleanedLines.hasSuffix("\n") || cleanedLines.isEmpty ? "\n" : "\n\n"
            let updated = cleanedLines + separator + expectedBlock
            try? updated.write(toFile: Self.pfConfPath, atomically: true, encoding: .utf8)
            chmod(Self.pfConfPath, 0o644)
            _ = runPFControl(["-f", Self.pfConfPath])
        } else if existingAnchor != anchorRules || !isAnchorLoaded() {
            _ = runPFControl(["-f", Self.pfConfPath])
        }
    }

    private func isAnchorLoaded() -> Bool {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/sbin/pfctl")
        process.arguments = ["-a", Self.anchorName, "-sr"]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return false
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let output = String(data: data, encoding: .utf8) ?? ""
        return output.contains(Self.tableName)
    }

    private func resolveWithDig(host: String, recordType: String) -> [String] {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/dig")
        process.arguments = ["+short", "+time=1", "+tries=1", "@1.1.1.1", host, recordType]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return []
        }
        guard process.terminationStatus == 0 else { return [] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let output = String(data: data, encoding: .utf8) else { return [] }

        return output
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { line in
                !line.isEmpty && !line.hasSuffix(".") && (line.contains(".") || line.contains(":"))
            }
    }

    private func removeManagedPFBlock(from content: String) -> String {
        let lines = content.components(separatedBy: .newlines)
        var result: [String] = []
        var insideBlock = false

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed == Self.pfBeginMarker {
                insideBlock = true
                continue
            }
            if trimmed == Self.pfEndMarker {
                insideBlock = false
                continue
            }
            if !insideBlock {
                result.append(line)
            }
        }

        while result.last?.isEmpty == true && result.dropLast().last?.isEmpty == true {
            result.removeLast()
        }

        return result.joined(separator: "\n")
    }

    @discardableResult
    private func runPFControl(_ arguments: [String]) -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/sbin/pfctl")
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus
        } catch {
            return -1
        }
    }
}
