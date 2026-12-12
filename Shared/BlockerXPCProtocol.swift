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

enum DomainExpander {
    private static let companionDomains: [String: [String]] = [
        "facebook.com": [
            "web.facebook.com", "m.facebook.com", "mobile.facebook.com", "mbasic.facebook.com",
            "l.facebook.com", "lm.facebook.com", "graph.facebook.com", "b-graph.facebook.com",
            "edge-chat.facebook.com", "pixel.facebook.com", "fb.com", "www.fb.com",
            "fb.me", "www.fb.me", "connect.facebook.net", "fbcdn.net", "static.xx.fbcdn.net"
        ],
        "fb.com": [
            "facebook.com", "www.facebook.com", "web.facebook.com", "m.facebook.com",
            "l.facebook.com", "fbcdn.net", "connect.facebook.net"
        ],
        "youtube.com": [
            "m.youtube.com", "music.youtube.com", "youtu.be", "www.youtu.be"
        ],
        "instagram.com": [
            "i.instagram.com", "graph.instagram.com"
        ],
        "x.com": [
            "mobile.x.com", "api.x.com", "twitter.com", "www.twitter.com", "mobile.twitter.com"
        ],
        "twitter.com": [
            "mobile.twitter.com", "x.com", "www.x.com", "mobile.x.com"
        ],
        "tiktok.com": [
            "m.tiktok.com", "vm.tiktok.com", "vt.tiktok.com"
        ],
        "reddit.com": [
            "old.reddit.com", "new.reddit.com", "np.reddit.com", "redd.it"
        ]
    ]

    private static let metaCIDRs: [String] = [
        "31.13.24.0/21",
        "31.13.64.0/18",
        "57.144.0.0/14",
        "66.220.144.0/20",
        "69.63.176.0/20",
        "69.171.224.0/19",
        "102.132.96.0/20",
        "129.134.0.0/16",
        "157.240.0.0/16",
        "163.70.128.0/17",
        "173.252.64.0/18",
        "185.60.216.0/22",
        "185.89.216.0/22",
        "2a03:2880::/32"
    ]

    static func expandedHosts(for domains: [String]) -> [String] {
        var result: [String] = []
        var seen = Set<String>()

        func appendIfValid(_ host: String) {
            let normalized = host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard DomainValidator.isValidDomain(normalized), seen.insert(normalized).inserted else {
                return
            }
            result.append(normalized)
        }

        for domain in domains {
            let clean = domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            appendIfValid(clean)
            if !clean.hasPrefix("www.") {
                appendIfValid("www.\(clean)")
            }
            if let companions = companionDomains[clean] {
                for companion in companions {
                    appendIfValid(companion)
                }
            }
        }

        return result
    }

    static func knownCIDRs(for domains: [String]) -> [String] {
        let normalizedSet = Set(domains.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        let usesMeta = !normalizedSet.isDisjoint(with: ["facebook.com", "fb.com", "instagram.com", "messenger.com"])
        return usesMeta ? metaCIDRs : []
    }
}
