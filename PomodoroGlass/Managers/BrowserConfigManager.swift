import AppKit
import Foundation

struct BrowserConfigResult {
    let updatedBrowsers: [String]
    let runningBrowsersToRestart: [String]
}

@MainActor
enum BrowserConfigManager {
    private static let chromiumBrowsers: [(name: String, bundleId: String)] = [
        ("Google Chrome", "com.google.Chrome"),
        ("Brave", "com.brave.Browser"),
        ("Microsoft Edge", "com.microsoft.edgemac"),
        ("Arc", "company.thebrowser.Browser")
    ]

    static func disableSecureDNSInBrowsers() -> BrowserConfigResult {
        var updated: [String] = []
        var runningToRestart: [String] = []

        let runningIds = Set(
            NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)
        )

        for browser in chromiumBrowsers {
            let isInstalled = NSWorkspace.shared.urlForApplication(withBundleIdentifier: browser.bundleId) != nil
            guard isInstalled else { continue }

            if let defaults = UserDefaults(suiteName: browser.bundleId) {
                defaults.set("off", forKey: "DnsOverHttpsMode")
                defaults.set(false, forKey: "BuiltInDnsClientEnabled")
                defaults.synchronize()
                updated.append(browser.name)

                if runningIds.contains(browser.bundleId) {
                    runningToRestart.append(browser.name)
                }
            }
        }

        return BrowserConfigResult(
            updatedBrowsers: updated,
            runningBrowsersToRestart: runningToRestart
        )
    }
}
