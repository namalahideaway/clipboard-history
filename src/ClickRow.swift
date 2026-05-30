import Cocoa
import SwiftUI

/// AppKit-backed clickable row. SwiftUI Buttons inside an NSPanel hosted via
/// NSHostingView can drop their first click when a sibling TextField is
/// competing for focus. Routing clicks through a custom NSView whose hitTest
/// claims all hits sidesteps the issue entirely.
struct ClickRow<Content: View>: NSViewRepresentable {
    let selected: Bool
    /// Whether this item carries formatting (enables the "Paste as Plain Text" menu item).
    var canPlain: Bool = false
    /// Bool arg = true when ⌥ (Option) was held during the click → paste plain.
    let onClick: (Bool) -> Void
    /// Right-click menu paste. Bool arg = true for "Paste as Plain Text".
    var onContextPaste: ((Bool) -> Void)? = nil
    var onDelete: (() -> Void)? = nil
    @ViewBuilder let content: () -> Content

    func makeNSView(context: Context) -> RowNSView {
        let v = RowNSView()
        wire(v)
        v.setContent(AnyView(content()))
        return v
    }

    func updateNSView(_ nsView: RowNSView, context: Context) {
        wire(nsView)
        nsView.setContent(AnyView(content()))
    }

    private func wire(_ v: RowNSView) {
        v.onClick = onClick
        v.onContextPaste = onContextPaste
        v.onDelete = onDelete
        v.canPlain = canPlain
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: RowNSView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 440, height: 60)
    }
}

final class RowNSView: NSView {
    var onClick: ((Bool) -> Void)?
    var onContextPaste: ((Bool) -> Void)?
    var onDelete: (() -> Void)?
    var canPlain: Bool = false

    private var host: NSHostingView<AnyView>?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError() }

    func setContent(_ view: AnyView) {
        if let host = host {
            host.rootView = view
        } else {
            let h = NSHostingView(rootView: view)
            h.translatesAutoresizingMaskIntoConstraints = false
            addSubview(h)
            NSLayoutConstraint.activate([
                h.leadingAnchor.constraint(equalTo: leadingAnchor),
                h.trailingAnchor.constraint(equalTo: trailingAnchor),
                h.topAnchor.constraint(equalTo: topAnchor),
                h.bottomAnchor.constraint(equalTo: bottomAnchor),
            ])
            host = h
        }
    }

    /// Claim every click within our frame so the SwiftUI content beneath
    /// doesn't see (and possibly drop) it.
    override func hitTest(_ point: NSPoint) -> NSView? {
        return frame.contains(point) ? self : nil
    }

    /// Accept the click immediately even if the window isn't yet key.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        let plain = event.modifierFlags.contains(.option)
        Log.info("RowNSView.mouseDown plain=\(plain)")
        onClick?(plain)
    }

    /// Right-click → context menu with explicit paste options.
    override func rightMouseDown(with event: NSEvent) {
        let menu = NSMenu()
        let paste = menu.addItem(withTitle: "Paste", action: #selector(ctxPaste), keyEquivalent: "")
        paste.target = self
        if canPlain {
            let plain = menu.addItem(withTitle: "Paste as Plain Text", action: #selector(ctxPastePlain), keyEquivalent: "")
            plain.target = self
        }
        menu.addItem(.separator())
        let del = menu.addItem(withTitle: "Delete", action: #selector(ctxDelete), keyEquivalent: "")
        del.target = self
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    @objc private func ctxPaste() { onContextPaste?(false) }
    @objc private func ctxPastePlain() { onContextPaste?(true) }
    @objc private func ctxDelete() { onDelete?() }
}
