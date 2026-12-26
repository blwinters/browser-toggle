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

    @objc private func choose(_ sender: NSMenuItem) {
        if let browser = sender.representedObject as? Browser { select(browser) }
    }

    @objc private func loginClicked() {
        toggleLogin()
    }
}
