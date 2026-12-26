import AppKit
import ServiceManagement
import XCTest

@MainActor
private final class TestWorkspace: BrowserWorkspace {
    let safari = Handler(url: URL(fileURLWithPath: "/Safari.app"), bundleID: "com.apple.Safari")
    let chrome = Handler(url: URL(fileURLWithPath: "/Chrome.app"), bundleID: "com.google.Chrome")
    var http: Handler?
    var https: Handler?
    var missing: Browser?
    var onRequest: (() async throws -> Void)?
    var onHTTPRead: (() -> Void)?
    var requests: [String] = []

    func handler(for scheme: String) -> Handler? {
        if scheme == "http" { onHTTPRead?() }
        return switch scheme {
        case "http": http
        case "https": https
        default: nil
        }
    }

    func installedURL(for browser: Browser) -> URL? {
        guard browser != missing else { return nil }
        return browser == .safari ? safari.url : chrome.url
    }

    func setDefault(_ url: URL, for scheme: String) async throws {
        requests.append(scheme)
        if let onRequest {
            try await onRequest()
        } else {
            http = url == safari.url ? safari : chrome
            https = http
        }
    }
}

final class BrowserToggleTests: XCTestCase {
    @MainActor func testStatusIconsAreDistinctMonochromeTemplates() async throws {
        let w = TestWorkspace()
        let safari = try XCTUnwrap(StatusIcon.image(for: w.safari))
        let chrome = try XCTUnwrap(StatusIcon.image(for: w.chrome))
        XCTAssertTrue(safari.isTemplate)
        XCTAssertTrue(chrome.isTemplate)
        XCTAssertNotEqual(try XCTUnwrap(safari.tiffRepresentation), try XCTUnwrap(chrome.tiffRepresentation))
    }

    @MainActor func testToggleBothWaysRequestsOnlyHTTP() async {
        let w = TestWorkspace()
        w.http = w.chrome
        w.https = w.chrome
        let controller = BrowserController(workspace: w)
        let first = await controller.change()
        XCTAssertNil(first)
        XCTAssertEqual(controller.http, w.safari)
        XCTAssertEqual(controller.https, w.safari)
        let second = await controller.change()
        XCTAssertNil(second)
        XCTAssertEqual(controller.http, w.chrome)
        XCTAssertEqual(controller.https, w.chrome)
        XCTAssertEqual(w.requests, ["http", "http"])
    }

    @MainActor func testRefreshAndToggleReadExternalChanges() async {
        let w = TestWorkspace()
        let controller = BrowserController(workspace: w)
        w.http = w.safari
        controller.refresh()
        XCTAssertEqual(controller.http, w.safari)
        w.http = Handler(url: URL(fileURLWithPath: "/Other.app"), bundleID: "other")
        w.https = w.http
        controller.refresh()
        XCTAssertEqual(controller.http, w.http)
        _ = await controller.change()
        XCTAssertEqual(controller.http, w.safari)
        w.http = w.chrome
        _ = await controller.change()
        XCTAssertEqual(controller.http, w.safari)
        XCTAssertEqual(w.requests.count, 2)
    }

    @MainActor func testDeclineKeepsActualHandlerAndAllowsRetry() async {
        let w = TestWorkspace()
        w.http = w.chrome
        w.https = w.chrome
        w.onRequest = { throw CocoaError(.userCancelled) }
        let controller = BrowserController(workspace: w)
        let message = await controller.change()
        XCTAssertNil(message)
        XCTAssertEqual(controller.http, w.chrome)
        XCTAssertFalse(controller.isSwitching)
        w.onRequest = nil
        _ = await controller.change()
        XCTAssertEqual(controller.http, w.safari)
    }

    @MainActor func testWrappedDeclineIsQuietButRealFileErrorsAreReported() async {
        let w = TestWorkspace()
        w.http = w.safari
        w.https = w.safari
        let controller = BrowserController(workspace: w)
        w.onRequest = {
            let cancel = NSError(domain: NSOSStatusErrorDomain, code: -128)
            throw CocoaError(.fileReadUnknown, userInfo: [NSUnderlyingErrorKey: cancel])
        }
        let declined = await controller.change()
        XCTAssertNil(declined)
        XCTAssertTrue(controller.matches(.safari))
        w.onRequest = { throw CocoaError(.fileReadUnknown) }
        let failed = await controller.change()
        XCTAssertNotNil(failed)
        XCTAssertEqual(w.requests, ["http", "http"])
    }

    @MainActor func testUnchangedHTTPWarnsAfterSuccessfulRequest() async {
        let w = TestWorkspace()
        w.http = w.chrome
        w.https = w.chrome
        w.onRequest = {}
        let controller = BrowserController(workspace: w)
        let message = await controller.change(to: .safari)
        XCTAssertTrue(message?.contains("HTTP switch to Safari") == true)
        XCTAssertEqual(controller.http, w.chrome)
        XCTAssertFalse(controller.isSwitching)
        XCTAssertEqual(w.requests, ["http"])
    }

    @MainActor func testOnlyHTTPSChangesStillWarnsAboutHTTP() async {
        let w = TestWorkspace()
        w.http = w.safari
        w.https = w.safari
        w.onRequest = { [unowned w] in w.https = w.chrome }
        let controller = BrowserController(workspace: w)
        let message = await controller.change(to: .chrome)
        XCTAssertTrue(message?.contains("HTTP switch to Google Chrome") == true)
        XCTAssertEqual(controller.http, w.safari)
        XCTAssertEqual(controller.https, w.chrome)
        XCTAssertEqual(w.requests, ["http"])
    }

    @MainActor func testDelayedHandlersConvergeWithoutAnotherRequest() async {
        let w = TestWorkspace()
        w.http = w.chrome
        w.https = w.chrome
        var reads = 0
        w.onRequest = { [unowned w] in
            w.onHTTPRead = { [unowned w] in
                reads += 1
                if reads == 2 { w.http = w.safari }
                if reads == 3 { w.https = w.safari }
            }
        }
        let controller = BrowserController(workspace: w)
        let message = await controller.change()
        XCTAssertNil(message)
        XCTAssertEqual(reads, 3)
        XCTAssertTrue(controller.matches(.safari))
        XCTAssertEqual(w.requests, ["http"])
    }

    @MainActor func testMismatchWarnsWithoutWritingHTTPS() async {
        let w = TestWorkspace()
        w.https = w.chrome
        w.onRequest = { [unowned w] in w.http = w.safari }
        let controller = BrowserController(workspace: w)
        let message = await controller.change(to: .safari)
        XCTAssertTrue(message?.contains("HTTPS") == true)
        XCTAssertEqual(controller.http, w.safari)
        XCTAssertEqual(controller.https, w.chrome)
        XCTAssertEqual(w.requests, ["http"])
    }

    @MainActor func testMissingAndAlreadySelectedBrowsersDoNotPrompt() async {
        let w = TestWorkspace()
        w.missing = .chrome
        w.http = w.safari
        w.https = w.safari
        let controller = BrowserController(workspace: w)
        let missing = await controller.change()
        XCTAssertTrue(missing?.contains("Chrome") == true)
        let unchanged = await controller.change(to: .safari)
        XCTAssertNil(unchanged)
        XCTAssertEqual(controller.http, w.safari)
        XCTAssertTrue(w.requests.isEmpty)
    }

    @MainActor func testRepeatedClicksWhileWaitingAreIgnored() async {
        let w = TestWorkspace()
        let controller = BrowserController(workspace: w)
        w.onRequest = { [unowned controller, unowned w] in
            XCTAssertTrue(controller.isSwitching)
            w.onRequest = nil
            _ = await controller.change(to: .chrome)
            w.http = w.safari
            w.https = w.safari
        }
        _ = await controller.change()
        XCTAssertEqual(w.requests, ["http"])
        XCTAssertFalse(controller.isSwitching)
        XCTAssertEqual(controller.http, w.safari)
    }

    @MainActor func testMenuReflectsActualDefaultsAvailabilityAndLogin() async {
        let w = TestWorkspace()
        w.http = w.chrome
        w.https = w.chrome
        w.missing = .safari
        let controller = BrowserController(workspace: w)
        controller.refresh()
        var selected: Browser?
        var loginToggled = false
        // An unhosted XCTest bundle needs NSApplication for menu action dispatch.
        _ = NSApplication.shared
        let status = StatusMenu(controller: controller, login: .enabled,
                                select: { selected = $0 }, toggleLogin: { loginToggled = true })
        let menu = status.menu
        XCTAssertEqual(menu.items.filter { !$0.isSeparatorItem }.map(\.title),
                       ["About Browser Toggle", "Set Safari", "Set Chrome", "Launch at Login", "Quit"])
        XCTAssertEqual(menu.item(withTitle: "Set Safari")?.isEnabled, false)
        XCTAssertEqual(menu.item(withTitle: "Set Chrome")?.state, .on)
        XCTAssertEqual(menu.item(withTitle: "Launch at Login")?.state, .on)
        for title in ["Set Chrome", "Launch at Login"] {
            if let item = menu.item(withTitle: title) {
                menu.performActionForItem(at: menu.index(of: item))
            }
        }
        XCTAssertEqual(selected, .chrome)
        XCTAssertTrue(loginToggled)
    }

    @MainActor func testAboutIsFirstAndLinksToManagementLocations() async throws {
        _ = NSApplication.shared
        let status = StatusMenu(controller: BrowserController(workspace: TestWorkspace()), login: .notRegistered,
                                select: { _ in XCTFail("Unexpected switch") }, toggleLogin: { XCTFail("Unexpected login change") })
        let first = try XCTUnwrap(status.menu.items.first)
        XCTAssertEqual(first.title, "About Browser Toggle")
        XCTAssertNotNil(first.action)
        XCTAssertTrue(status.menu.items[1].isSeparatorItem)
        let credits = StatusMenu.aboutCredits()
        var links = [URL]()
        credits.enumerateAttribute(.link, in: NSRange(location: 0, length: credits.length)) { value, _, _ in
            if let url = value as? URL { links.append(url) }
        }
        #if DEBUG
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let project = source.appendingPathComponent("BrowserToggle.xcodeproj")
        XCTAssertTrue(links.contains(project))
        #else
        XCTAssertFalse(links.contains { $0.pathExtension == "xcodeproj" })
        #endif
        XCTAssertTrue(links.contains(Bundle.main.bundleURL.deletingLastPathComponent()))
        XCTAssertTrue(links.contains { $0.absoluteString == "https://github.com/blwinters/browser-toggle" })
    }

    @MainActor func testSplitDefaultsAndPendingLoginAreNotChecked() async {
        let w = TestWorkspace()
        w.http = w.safari
        w.https = w.chrome
        let controller = BrowserController(workspace: w)
        controller.refresh()
        let status = StatusMenu(controller: controller, login: .requiresApproval,
                                select: { _ in }, toggleLogin: {})
        XCTAssertEqual(status.menu.item(withTitle: "Set Safari")?.state, .off)
        XCTAssertEqual(status.menu.item(withTitle: "Set Chrome")?.state, .off)
        XCTAssertEqual(status.menu.item(withTitle: "Launch at Login")?.state, .mixed)
    }
}
