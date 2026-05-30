import Cocoa
import Carbon.HIToolbox

/// Writes a ClipboardItem back to the system pasteboard and synthesizes
/// ⌘V to the frontmost (target) application so the item is pasted there.
enum Paster {
    /// Write the item to the pasteboard.
    /// - Parameter plainTextOnly: when true, write ONLY the unstyled string so
    ///   the target app pastes plain text with no formatting. Falls back to the
    ///   full write if the item has no extractable plain text (e.g. an image).
    static func writeToPasteboard(_ item: ClipboardItem, plainTextOnly: Bool = false) {
        let pb = NSPasteboard.general
        // Mark that the next change event is from us so the monitor ignores it.
        ClipboardMonitor.shared.suppressNextChange = true

        pb.clearContents()

        if plainTextOnly, let plain = item.plainTextString {
            pb.setString(plain, forType: .string)
            return
        }

        let pbItem = NSPasteboardItem()
        for (type, data) in item.representations {
            pbItem.setData(data, forType: NSPasteboard.PasteboardType(type))
        }
        pb.writeObjects([pbItem])
    }

    /// Synthesize ⌘V to the system. Requires Accessibility permission.
    static func sendPaste() {
        let src = CGEventSource(stateID: .combinedSessionState)

        let vKeyCode: CGKeyCode = CGKeyCode(kVK_ANSI_V)
        let cmdDown = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(kVK_Command), keyDown: true)
        let vDown = CGEvent(keyboardEventSource: src, virtualKey: vKeyCode, keyDown: true)
        let vUp = CGEvent(keyboardEventSource: src, virtualKey: vKeyCode, keyDown: false)
        let cmdUp = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(kVK_Command), keyDown: false)

        vDown?.flags = .maskCommand
        vUp?.flags = .maskCommand

        let loc = CGEventTapLocation.cghidEventTap
        cmdDown?.post(tap: loc)
        vDown?.post(tap: loc)
        vUp?.post(tap: loc)
        cmdUp?.post(tap: loc)
    }

    /// Check whether the process has Accessibility permission.
    @discardableResult
    static func ensureAccessibilityPermission(prompt: Bool = true) -> Bool {
        let key = "AXTrustedCheckOptionPrompt" as CFString
        let opts: [CFString: Any] = [key: prompt as CFBoolean]
        return AXIsProcessTrustedWithOptions(opts as CFDictionary)
    }
}
