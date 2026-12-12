import Foundation

@main
struct ValidatorAndHostsTests {
    static func assertEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String) {
        if actual != expected {
            fputs("FAIL: \(message) — expected \(expected), got \(actual)\n", stderr)
            exit(1)
        }
    }

    static func assertTrue(_ condition: Bool, _ message: String) {
        if !condition {
            fputs("FAIL: \(message)\n", stderr)
            exit(1)
        }
    }

    static func main() throws {
        // 1. Domain normalization tests
        assertEqual(DomainValidator.normalize("https://www.youtube.com/watch?v=abc"), "youtube.com", "Normalize full YouTube URL")
        assertEqual(DomainValidator.normalize("http://reddit.com/r/swift"), "reddit.com", "Normalize HTTP URL with path")
        assertEqual(DomainValidator.normalize("  WWW.X.COM "), "x.com", "Normalize uppercase with www")
        assertEqual(DomainValidator.normalize("instagram.com"), "instagram.com", "Normalize plain domain")
        assertEqual(DomainValidator.normalize("localhost"), nil, "Reject localhost")
        assertEqual(DomainValidator.normalize("bad domain.com"), nil, "Reject domain with space")
        assertEqual(DomainValidator.normalize("evil.com;rm -rf /"), nil, "Reject shell metacharacters")
        assertEqual(DomainValidator.normalize("127.0.0.1"), nil, "Reject IP address")

        // 2. Strict validator tests
        assertTrue(DomainValidator.isValidDomain("youtube.com"), "Valid domain youtube.com")
        assertTrue(DomainValidator.isValidDomain("sub.domain.co.uk"), "Valid subdomain")
        assertTrue(!DomainValidator.isValidDomain("youtube.com\n127.0.0.1 evil.com"), "Reject newline injection")
        assertTrue(!DomainValidator.isValidDomain("-bad.com"), "Reject leading hyphen")

        // 3. HostsFileEditor atomic block tests
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("pomodoro-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let hostsFile = tempDir.appendingPathComponent("hosts")
        let initialHosts = """
        ##
        # Host Database
        ##
        127.0.0.1\tlocalhost
        ::1             localhost
        192.168.1.50    my-nas.local
        """
        try initialHosts.write(to: hostsFile, atomically: true, encoding: .utf8)

        let editor = HostsFileEditor(hostsPath: hostsFile.path, shouldFlushDNS: false)
        try editor.applyBlock(domains: ["youtube.com", "x.com"])

        let afterApply = try String(contentsOfFile: hostsFile.path, encoding: .utf8)
        assertTrue(afterApply.contains("127.0.0.1\tlocalhost"), "Preserve localhost")
        assertTrue(afterApply.contains("192.168.1.50    my-nas.local"), "Preserve custom user entry")
        assertTrue(afterApply.contains("# BEGIN POMODORO_GLASS_BLOCKER"), "Contain begin marker")
        assertTrue(afterApply.contains("127.0.0.1 youtube.com"), "Contain IPv4 youtube.com")
        assertTrue(afterApply.contains("127.0.0.1 www.youtube.com"), "Contain IPv4 www.youtube.com")
        assertTrue(afterApply.contains("::1 youtube.com"), "Contain IPv6 youtube.com")
        assertTrue(afterApply.contains("::1 www.youtube.com"), "Contain IPv6 www.youtube.com")
        assertTrue(afterApply.contains("# END POMODORO_GLASS_BLOCKER"), "Contain end marker")

        // Check permissions 0644
        let attrs = try FileManager.default.attributesOfItem(atPath: hostsFile.path)
        let perms = (attrs[.posixPermissions] as? NSNumber)?.intValue
        assertEqual(perms, 0o644, "Hosts file permissions must be 0644")

        // Reject invalid domain without corrupting file
        var threwInvalid = false
        do {
            try editor.applyBlock(domains: ["youtube.com", "bad domain"])
        } catch {
            threwInvalid = true
        }
        assertTrue(threwInvalid, "applyBlock must throw on invalid domain")

        // Clear block and verify user content remains intact
        try editor.clearBlock()
        let afterClear = try String(contentsOfFile: hostsFile.path, encoding: .utf8)
        assertTrue(!afterClear.contains("POMODORO_GLASS_BLOCKER"), "Markers removed on clearBlock")
        assertTrue(!afterClear.contains("youtube.com"), "Blocked domain removed on clearBlock")
        assertTrue(afterClear.contains("192.168.1.50    my-nas.local"), "Custom user entry preserved after clearBlock")

        // 4. DomainExpander tests (Facebook companion domains & Meta CIDRs)
        let fbExpanded = DomainExpander.expandedHosts(for: ["facebook.com"])
        assertTrue(fbExpanded.contains("facebook.com"), "Expanded Facebook must contain facebook.com")
        assertTrue(fbExpanded.contains("www.facebook.com"), "Expanded Facebook must contain www.facebook.com")
        assertTrue(fbExpanded.contains("web.facebook.com"), "Expanded Facebook must contain web.facebook.com")
        assertTrue(fbExpanded.contains("m.facebook.com"), "Expanded Facebook must contain m.facebook.com")
        assertTrue(fbExpanded.contains("fb.com"), "Expanded Facebook must contain fb.com")
        assertTrue(fbExpanded.contains("fbcdn.net"), "Expanded Facebook must contain fbcdn.net")
        let fbCIDRs = DomainExpander.knownCIDRs(for: ["facebook.com"])
        assertTrue(fbCIDRs.contains("57.144.0.0/14"), "Facebook must include Meta 57.144.0.0/14 CIDR")
        assertTrue(fbCIDRs.contains("163.70.128.0/17"), "Facebook must include Meta 163.70.128.0/17 CIDR")
        assertTrue(DomainExpander.knownCIDRs(for: ["example.com"]).isEmpty, "Unrelated domain must not include Meta CIDRs")

        print("ALL TESTS PASSED")
    }
}
