import Cocoa
import SwiftUI

/// Borderless floating panel that hosts the SwiftUI overlay.
/// Handles arrow / return / escape keys at the AppKit level so keyboard
/// navigation works even while the SwiftUI search field has focus.
final class OverlayPanel: NSPanel {
    let model = OverlayModel()
    private var previousApp: NSRunningApplication?

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 540),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        self.isFloatingPanel = true
        self.level = .mainMenu + 2
        self.backgroundColor = .clear
        self.isOpaque = false
        self.hasShadow = true
        self.hidesOnDeactivate = false
        self.isReleasedWhenClosed = false
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        self.animationBehavior = .utilityWindow

        let view = OverlayView(model: model)
        let host = NSHostingView(rootView: view)
        host.frame = NSRect(x: 0, y: 0, width: 460, height: 540)
        self.contentView = host
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override var acceptsFirstResponder: Bool { true }

    /// Guard so resignKey doesn't dismiss the panel during the brief moment
    /// between makeKeyAndOrderFront and the activation actually completing.
    private var armed: Bool = false

    /// Show the panel near the current mouse location, remember which app
    /// to restore focus to, and become key for keyboard input.
    func present() {
        // Refresh model from store.
        model.reload()
        model.selectedIndex = 0
        model.query = ""
        model.optionHeld = false
        model.stickyPlain = false
        model.axGranted = Paster.ensureAccessibilityPermission(prompt: false)

        // Remember the currently active app so we can return focus to it on paste.
        previousApp = NSWorkspace.shared.frontmostApplication
        Log.info("present() items=\(model.items.count) ax=\(model.axGranted) previousApp=\(previousApp?.localizedName ?? "nil")")

        positionNearMouse()
        makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        // Arm outside-click dismissal after the activation settles.
        armed = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.armed = true
        }
    }

    func dismiss() {
        armed = false
        orderOut(nil)
    }

    /// When the panel loses key status (user clicked outside, switched apps,
    /// etc.) hide it. Guarded by `armed` so the activation handshake on
    /// present() doesn't immediately self-close.
    override func resignKey() {
        super.resignKey()
        if armed && isVisible {
            armed = false
            orderOut(nil)
        }
    }

    /// Paste an item: restore focus to previous app, write item to clipboard,
    /// then synthesize ⌘V. If Accessibility permission is missing we surface
    /// the failure with a modal alert because macOS silently drops the keystroke.
    func paste(_ item: ClipboardItem, plainText: Bool = false) {
        let ax = Paster.ensureAccessibilityPermission(prompt: false)
        Log.info("paste() kind=\(item.kind.rawValue) plain=\(plainText) ax=\(ax) targetApp=\(previousApp?.localizedName ?? "nil")")

        if !ax {
            // Don't pretend to paste. Keep the panel visible and explain the
            // problem in a modal that the user cannot miss.
            showAXBlockingAlert(for: item)
            return
        }

        // Hide overlay first so the target app regains focus cleanly.
        armed = false
        model.optionHeld = false
        orderOut(nil)

        // Restore previous frontmost app.
        let target = previousApp
        target?.activate(options: [])

        // Promote the item in history.
        HistoryStore.shared.promote(item)

        // Write to pasteboard (optionally stripping formatting) and send ⌘V
        // after a brief delay so the target app has finished becoming active.
        Paster.writeToPasteboard(item, plainTextOnly: plainText)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            Paster.sendPaste()
            Log.info("paste() sent ⌘V plain=\(plainText)")
        }
    }

    /// Shown when the user picks an item but the app lacks Accessibility
    /// permission. Offers them: open Settings, just copy (manual paste), or cancel.
    private func showAXBlockingAlert(for item: ClipboardItem) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Turn on Accessibility to enable pasting"
        alert.informativeText = """
        macOS will not let ClipboardHistory place items into other apps until you turn it on in:
        System Settings → Privacy & Security → Accessibility

        Flip the ClipboardHistory switch ON, and selecting an item will paste automatically. No other app can bypass this macOS rule.
        """
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Open Accessibility Settings")
        alert.addButton(withTitle: "Cancel")
        let resp = alert.runModal()
        switch resp {
        case .alertFirstButtonReturn:
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
            armed = false
            orderOut(nil)
        default:
            break
        }
    }

    private func positionNearMouse() {
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) })
                ?? NSScreen.main else { return }
        let mouse = NSEvent.mouseLocation
        let w = frame.width
        let h = frame.height
        var x = mouse.x - w / 2
        var y = mouse.y - h - 12 // appear slightly below the cursor
        // Clamp to visible screen frame
        let v = screen.visibleFrame
        x = max(v.minX + 8, min(x, v.maxX - w - 8))
        y = max(v.minY + 8, min(y, v.maxY - h - 8))
        setFrameOrigin(NSPoint(x: x, y: y))
    }

    // MARK: - Key handling

    override func keyDown(with event: NSEvent) {
        switch Int(event.keyCode) {
        case 53: // Escape
            dismiss()
            return
        case 36, 76: // Return, Enter — ⌥ pastes plain text
            model.pasteSelected(plainText: event.modifierFlags.contains(.option))
            return
        case 125: // Down arrow
            model.moveDown()
            return
        case 126: // Up arrow
            model.moveUp()
            return
        case 51, 117: // Delete (backspace) and Forward Delete
            // Only treat as delete-item when modifier ⌘ is held — otherwise the
            // user is editing the search field.
            if event.modifierFlags.contains(.command) {
                model.deleteSelected()
                return
            }
        default:
            break
        }
        super.keyDown(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        dismiss()
    }

    /// Track ⌥ live so the overlay can show "PLAIN TEXT" mode while held.
    override func flagsChanged(with event: NSEvent) {
        let held = event.modifierFlags.contains(.option)
        if model.optionHeld != held { model.optionHeld = held }
        super.flagsChanged(with: event)
    }
}
