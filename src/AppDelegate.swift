import Cocoa
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var overlay: OverlayPanel!
    private var statusItem: NSStatusItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        // We are an LSUIElement app (no Dock icon). Make sure of it at runtime
        // too in case Info.plist isn't honored when launched directly.
        NSApp.setActivationPolicy(.accessory)
        Log.info("=== app launched ===")

        // Register to launch automatically at login (self-contained, so the
        // shared build auto-starts on anyone's Mac without manual setup).
        registerLoginItem()

        overlay = OverlayPanel()
        overlay.model.onPaste = { [weak self] item, plain in
            self?.overlay.paste(item, plainText: plain)
        }
        overlay.model.onGrantTap = { [weak self] in
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
            self?.overlay.dismiss()
        }

        // Begin monitoring the system pasteboard + screenshot folder.
        ClipboardMonitor.shared.start()
        ScreenshotWatcher.shared.start()

        // Push live updates into the overlay model whenever history changes.
        HistoryStore.shared.onChange = { [weak self] in
            self?.overlay.model.reload()
        }
        overlay.model.reload()

        // Status bar icon.
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "Clipboard History")
            button.image?.isTemplate = true
        }
        statusItem.menu = buildMenu()

        // Register ⌃V global hotkey.
        HotKeyManager.shared.install { [weak self] in
            self?.toggleOverlay()
        }

        // Ask macOS to register this app in the Accessibility list and show
        // the native permission dialog (prompt:true). This guarantees there is
        // a switch for the user to flip in System Settings.
        let trusted = Paster.ensureAccessibilityPermission(prompt: true)
        Log.info("AX at launch trusted=\(trusted)")
        if !trusted {
            // Open the Accessibility pane directly so the toggle is one step away.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
            }
        }
    }

    private func showAXAlert() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Clipboard History needs Accessibility permission"
        alert.informativeText = """
        Without it, picking an item from the overlay can copy it to your clipboard but cannot paste it into the focused app (macOS silently blocks synthesized ⌘V).

        Click "Open Accessibility Settings", then enable ClipboardHistory in the list. If it isn't listed, click the + button and choose:
        ~/Applications/ClipboardHistory.app
        """
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Open Accessibility Settings")
        alert.addButton(withTitle: "Reveal App in Finder")
        alert.addButton(withTitle: "Later")
        let resp = alert.runModal()
        switch resp {
        case .alertFirstButtonReturn:
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
        case .alertSecondButtonReturn:
            let appURL = URL(fileURLWithPath: NSString("~/Applications/ClipboardHistory.app").expandingTildeInPath)
            NSWorkspace.shared.activateFileViewerSelecting([appURL])
        default: break
        }
    }

    private func registerLoginItem() {
        do {
            if SMAppService.mainApp.status != .enabled {
                try SMAppService.mainApp.register()
                Log.info("login item registered")
            }
        } catch {
            Log.info("login item register failed: \(error.localizedDescription)")
        }
    }

    private func buildMenu() -> NSMenu {
        let m = NSMenu()
        m.addItem(withTitle: "Show Clipboard History",
                  action: #selector(menuShow), keyEquivalent: "")
            .target = self
        m.addItem(NSMenuItem.separator())
        m.addItem(withTitle: "Clear History",
                  action: #selector(menuClear), keyEquivalent: "")
            .target = self
        m.addItem(withTitle: "Open Storage Folder",
                  action: #selector(menuOpenStorage), keyEquivalent: "")
            .target = self
        m.addItem(NSMenuItem.separator())
        m.addItem(withTitle: "Request Accessibility Permission",
                  action: #selector(menuRequestPerm), keyEquivalent: "")
            .target = self
        m.addItem(NSMenuItem.separator())
        m.addItem(withTitle: "Quit Clipboard History",
                  action: #selector(menuQuit), keyEquivalent: "q")
            .target = self
        return m
    }

    @objc private func menuShow() { toggleOverlay() }
    @objc private func menuClear() {
        HistoryStore.shared.clearAll()
    }
    @objc private func menuOpenStorage() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ClipboardHistory", isDirectory: true)
        NSWorkspace.shared.open(dir)
    }
    @objc private func menuRequestPerm() {
        _ = Paster.ensureAccessibilityPermission(prompt: true)
    }
    @objc private func menuQuit() { NSApp.terminate(nil) }

    private func toggleOverlay() {
        if overlay.isVisible {
            overlay.dismiss()
        } else {
            overlay.present()
        }
    }
}
