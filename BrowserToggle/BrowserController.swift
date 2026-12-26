import AppKit

enum Browser: String, CaseIterable {
    case safari = "com.apple.Safari"
    case chrome = "com.google.Chrome"
}

struct Handler: Equatable {
    let url: URL
    let bundleID: String?
}

@MainActor
protocol BrowserWorkspace {
    func handler(for scheme: String) -> Handler?
    func installedURL(for browser: Browser) -> URL?
    func setDefault(_ url: URL, for scheme: String) async throws
}

@MainActor
final class BrowserController {
    let workspace: BrowserWorkspace
    private(set) var http: Handler?
    private(set) var https: Handler?
    private(set) var isSwitching = false

    init(workspace: BrowserWorkspace) {
        self.workspace = workspace
    }

    func refresh() {
        http = workspace.handler(for: "http")
        https = workspace.handler(for: "https")
    }

    func matches(_ browser: Browser) -> Bool {
        http?.bundleID == browser.rawValue && https?.bundleID == browser.rawValue
    }

    // A nil target means a left click. Re-read the defaults in case the icon is stale.
    func change(to requested: Browser? = nil) async -> String? {
        guard !isSwitching else { return nil }
        refresh()
        let target = requested ?? (http?.bundleID == Browser.safari.rawValue ? .chrome : .safari)
        guard !matches(target) else { return nil }
        guard let url = workspace.installedURL(for: target) else {
            return "macOS couldn’t find \(target.name). Make sure it’s installed."
        }

        isSwitching = true
        defer { isSwitching = false }
        do {
            try await workspace.setDefault(url, for: "http")
        } catch {
            refresh()
            if Self.isUserCancellation(error as NSError) { return nil }
            return "Couldn’t set \(target.name). \(error.localizedDescription)"
        }

        // Launch Services may publish the two handlers a little apart.
        refresh()
        for _ in 0..<5 where !matches(target) {
            try? await Task.sleep(for: .milliseconds(150))
            refresh()
        }
        guard http?.bundleID == target.rawValue else {
            return "Couldn’t verify the HTTP switch to \(target.name). Check the default web browser in System Settings."
        }
        if https?.bundleID != target.rawValue {
            return "HTTP uses \(target.name), but HTTPS does not. Check the default web browser in System Settings."
        }
        return nil
    }

    private static func isUserCancellation(_ error: NSError) -> Bool {
        // NSWorkspace can wrap userCanceledErr in a generic file read error.
        let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError
        return [error, underlying].compactMap { $0 }.contains { cause in
            (cause.domain == NSCocoaErrorDomain && cause.code == NSUserCancelledError) ||
            (cause.domain == NSOSStatusErrorDomain && cause.code == Int(userCanceledErr))
        }
    }
}

extension Browser {
    var name: String { self == .safari ? "Safari" : "Google Chrome" }
}

struct SystemWorkspace: BrowserWorkspace {
    func handler(for scheme: String) -> Handler? {
        // NSWorkspace resolves the URL locally. This never opens a web page.
        guard let probe = URL(string: "\(scheme)://example.invalid/"),
              let app = NSWorkspace.shared.urlForApplication(toOpen: probe) else { return nil }
        return Handler(url: app, bundleID: Bundle(url: app)?.bundleIdentifier)
    }

    func installedURL(for browser: Browser) -> URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: browser.rawValue)
    }

    func setDefault(_ url: URL, for scheme: String) async throws {
        try await NSWorkspace.shared.setDefaultApplication(at: url, toOpenURLsWithScheme: scheme)
    }
}
