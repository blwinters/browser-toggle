import AppKit
import ServiceManagement

@MainActor
final class StatusMenu: NSObject {
    let menu = NSMenu()
    private let select: (Browser) -> Void
    private let toggleLogin: () -> Void

    init(controller: BrowserController, login: SMAppService.Status,
         select: @escaping (Browser) -> Void, toggleLogin: @escaping () -> Void) {
        self.select = select
        self.toggleLogin = toggleLogin
        super.init()
        menu.autoenablesItems = false
        menu.addItem(withTitle: "About Browser Toggle", action: #selector(showAbout), keyEquivalent: "")
            .target = self
        menu.addItem(.separator())

        for browser in Browser.allCases {
            let title = browser == .safari ? "Set Safari" : "Set Chrome"
            let item = menu.addItem(withTitle: title, action: #selector(choose), keyEquivalent: "")
            item.target = self
            item.representedObject = browser
            item.state = controller.matches(browser) ? .on : .off
            let installed = controller.workspace.installedURL(for: browser) != nil
            item.isEnabled = installed && !controller.isSwitching
            if !installed { item.toolTip = "\(browser.name) isn’t installed." }
        }

        menu.addItem(.separator())
        let launch = menu.addItem(withTitle: "Launch at Login", action: #selector(loginClicked), keyEquivalent: "")
        launch.target = self
        if login == .requiresApproval {
            launch.state = .mixed
            launch.toolTip = "Open Login Items in System Settings to approve Browser Toggle."
        } else {
            launch.state = login == .enabled ? .on : .off
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
            .target = NSApp
    }

    @objc private func showAbout() {
        var options: [NSApplication.AboutPanelOptionKey: Any] = [.credits: Self.aboutCredits()]
        if let icon = NSImage(systemSymbolName: "arrow.left.arrow.right.circle.fill", accessibilityDescription: nil) {
            options[.applicationIcon] = icon.withSymbolConfiguration(.init(pointSize: 56, weight: .regular))
        }
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: options)
    }

    static func aboutCredits() -> NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.paragraphSpacing = 5
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12), .paragraphStyle: style
        ]
        let credits = NSMutableAttributedString(string: "Switch between Safari and Chrome.", attributes: attributes)

        func appendLink(_ title: String, to url: URL) {
            credits.append(NSAttributedString(string: "\n", attributes: attributes))
            var link = attributes
            link[.link] = url
            credits.append(NSAttributedString(string: title, attributes: link))
        }

        #if DEBUG
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let project = source.appendingPathComponent("BrowserToggle.xcodeproj")
        if FileManager.default.fileExists(atPath: project.path) {
            appendLink("Xcode · " + (source.path as NSString).abbreviatingWithTildeInPath, to: project)
        }
        #endif
        if let repository = URL(string: "https://github.com/blwinters/browser-toggle") {
            appendLink("GitHub · blwinters/browser-toggle", to: repository)
        }
        let folder = Bundle.main.bundleURL.deletingLastPathComponent()
        appendLink("App folder · " + (folder.path as NSString).abbreviatingWithTildeInPath, to: folder)
        return credits
    }

    @objc private func choose(_ sender: NSMenuItem) {
        if let browser = sender.representedObject as? Browser { select(browser) }
    }

    @objc private func loginClicked() {
        toggleLogin()
    }
}
