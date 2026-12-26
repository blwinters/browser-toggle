import AppKit
import ServiceManagement

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let controller = BrowserController(workspace: SystemWorkspace())
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var displayedURL: URL?

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let button = item.button else { return }
        button.target = self
        button.action = #selector(clicked)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        refresh()

        // Also catch changes made while System Settings or another browser stays active.
        let timer = Timer.scheduledTimer(timeInterval: 3, target: self, selector: #selector(timerFired(_:)),
                                         userInfo: nil, repeats: true)
        timer.tolerance = 0.5
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(didWake(_:)), name: NSWorkspace.didWakeNotification, object: nil
        )
    }

    @objc private func timerFired(_ timer: Timer) {
        refresh()
    }

    @objc private func didWake(_ notification: Notification) {
        refresh()
    }

    private func refresh() {
        controller.refresh()
        guard let button = item.button else { return }
        let url = controller.http?.url
        if displayedURL != url || button.image == nil {
            displayedURL = url
            let icon = url.map { NSWorkspace.shared.icon(forFile: $0.path) }
                ?? NSImage(systemSymbolName: "globe", accessibilityDescription: "Browser Toggle")
            icon?.size = NSSize(width: 18, height: 18)
            button.image = icon
        }

        let name = url?.deletingPathExtension().lastPathComponent ?? "Unknown"
        let split = controller.http?.bundleID != controller.https?.bundleID
        button.toolTip = split ? "HTTP uses \(name). HTTPS differs." : "Default browser: \(name)"
        button.setAccessibilityLabel("Browser Toggle, \(name)")
    }

    @objc private func clicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            refresh()
            let status = StatusMenu(controller: controller, login: SMAppService.mainApp.status,
                                    select: { self.change(to: $0) }, toggleLogin: toggleLogin)
            // NSMenuItem targets are weak. Keep them alive through menu tracking.
            _ = withExtendedLifetime(status) {
                status.menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY + 3), in: sender)
            }
        } else {
            change()
        }
    }

    private func change(to browser: Browser? = nil) {
        Task {
            let message = await controller.change(to: browser)
            refresh()
            if let message { showWarning(message) }
        }
    }

    private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            switch service.status {
            case .enabled:
                try service.unregister()
            case .requiresApproval:
                SMAppService.openSystemSettingsLoginItems()
            case .notRegistered, .notFound:
                try service.register()
                if service.status == .requiresApproval {
                    SMAppService.openSystemSettingsLoginItems()
                }
            @unknown default:
                SMAppService.openSystemSettingsLoginItems()
            }
        } catch {
            showWarning("Couldn’t update Launch at Login. \(error.localizedDescription)")
        }
    }

    private func showWarning(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "Browser Toggle"
        alert.informativeText = message
        alert.alertStyle = .warning
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
