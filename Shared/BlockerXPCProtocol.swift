import Foundation

enum BlockerConstants {
    static let appBundleIdentifier = "com.pomodoroglass.app"
    static let helperMachServiceName = "com.pomodoroglass.helper"
    static let helperDaemonPlistName = "com.pomodoroglass.helper.plist"
    static let beginMarker = "# BEGIN POMODORO_GLASS_BLOCKER"
    static let endMarker = "# END POMODORO_GLASS_BLOCKER"
    static let hostsFilePath = "/etc/hosts"
}

@objc(BlockerXPCProtocol)
protocol BlockerXPCProtocol {
    func ping(reply: @escaping (Bool, String?) -> Void)
    func applyBlock(domains: [String], reply: @escaping (Bool, String?) -> Void)
    func clearBlock(reply: @escaping (Bool, String?) -> Void)
}

enum DomainValidator {
    /// Normalizes a user-entered URL or host string into a clean lowercase domain.
    /// Example: "https://www.youtube.com/watch?v=123" -> "youtube.com"
    static func normalize(_ rawInput: String) -> String? {
        var trimmed = rawInput
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        guard !trimmed.isEmpty else { return nil }

        // Reject inputs containing whitespace or control characters early
        if trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) != nil {
            return nil
        }

        // If the user pasted a URL without a scheme that has a path (e.g. "youtube.com/watch"),
        // prepend "https://" so URLComponents parses the host cleanly.
        if !trimmed.contains("://") {
            trimmed = "https://\(trimmed)"
        }

        guard let components = URLComponents(string: trimmed),
              var host = components.host?.lowercased(),
              !host.isEmpty else {
            return nil
        }

        if host.hasPrefix("www.") {
            host = String(host.dropFirst(4))
        }

        // Strip trailing dot if present (FQDN)
        if host.hasSuffix(".") {
            host.removeLast()
        }

        guard isValidDomain(host) else {
            return nil
        }

        return host
    }

    /// Strict RFC-compliant hostname validation for `/etc/hosts` safety.
    /// Rejects any whitespace, newlines, shell metacharacters, IP addresses, or localhost.
    static func isValidDomain(_ domain: String) -> Bool {
        guard !domain.isEmpty, domain.count <= 253 else {
            return false
        }

        // Prevent blocking localhost or empty labels
        if domain == "localhost" || domain.hasSuffix(".local") {
            return false
        }

        // Strict ASCII domain regex:
        // Labels of 1..63 alphanumeric/hyphen chars (not starting/ending with '-'),
        // separated by '.', ending with a TLD of at least 2 letters.
        let pattern = #"^(?=.{1,253}$)(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$"#
        return domain.range(of: pattern, options: .regularExpression) != nil
    }
}
