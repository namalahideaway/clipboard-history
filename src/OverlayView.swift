import Cocoa
import SwiftUI

/// Observable view model bridging HistoryStore and OverlayView.
final class OverlayModel: ObservableObject {
    @Published var items: [ClipboardItem] = []
    @Published var query: String = "" { didSet { clampSelection() } }
    @Published var selectedIndex: Int = 0
    /// Bumped only on arrow-key navigation, so the list scrolls the selection
    /// into view for the KEYBOARD — never in response to mouse movement.
    @Published var keyboardNavTick: Int = 0
    @Published var axGranted: Bool = true
    /// True while the user holds ⌥ — drives the live "plain text" affordance.
    @Published var optionHeld: Bool = false
    /// Sticky header toggle: when true, normal clicks/Return paste plain text.
    @Published var stickyPlain: Bool = false

    var onPaste: ((ClipboardItem, _ plainText: Bool) -> Void)?
    var onGrantTap: (() -> Void)?

    /// Whether a normal (no-modifier) paste would currently strip formatting.
    var effectivePlainForNormalPaste: Bool { optionHeld || stickyPlain }

    var filteredItems: [ClipboardItem] {
        if query.isEmpty { return items }
        let q = query.lowercased()
        return items.filter { it in
            if let t = it.plainText, t.lowercased().contains(q) { return true }
            if it.hasFiles {
                return it.fileURLs.contains { $0.lastPathComponent.lowercased().contains(q) }
            }
            return false
        }
    }

    func reload() {
        self.items = HistoryStore.shared.items
        clampSelection()
    }

    func clampSelection() {
        let n = filteredItems.count
        if n == 0 { selectedIndex = 0; return }
        if selectedIndex >= n { selectedIndex = n - 1 }
        if selectedIndex < 0 { selectedIndex = 0 }
    }

    func moveUp() {
        let n = filteredItems.count
        guard n > 0 else { return }
        selectedIndex = (selectedIndex - 1 + n) % n
        keyboardNavTick &+= 1
    }

    func moveDown() {
        let n = filteredItems.count
        guard n > 0 else { return }
        selectedIndex = (selectedIndex + 1) % n
        keyboardNavTick &+= 1
    }

    /// - Parameters:
    ///   - plainText: explicit plain request (⌥ held, or right-click "plain").
    ///   - respectSticky: when true, also honor the header Plain toggle. Set
    ///     false for the explicit right-click "Paste" item so it forces formatted.
    func pasteSelected(plainText: Bool = false, respectSticky: Bool = true) {
        let f = filteredItems
        guard selectedIndex >= 0, selectedIndex < f.count else { return }
        let effective = plainText || (respectSticky && stickyPlain)
        onPaste?(f[selectedIndex], effective)
    }

    func deleteSelected() {
        let f = filteredItems
        guard selectedIndex >= 0, selectedIndex < f.count else { return }
        HistoryStore.shared.delete(f[selectedIndex])
        reload()
    }
}

// MARK: - SwiftUI overlay content

struct OverlayView: View {
    @ObservedObject var model: OverlayModel

    var body: some View {
        VStack(spacing: 0) {
            header
            if !model.axGranted { axBanner }
            Divider().opacity(0.3)
            content
            Divider().opacity(0.3)
            footer
        }
        .frame(width: 460, height: 540)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 0.5)
        )
    }

    private var axBanner: some View {
        Button {
            model.onGrantTap?()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.white)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Accessibility permission required")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("Click here to grant — without it, picking an item only copies, doesn't paste")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.9))
                }
                Spacer()
                Image(systemName: "arrow.right.circle.fill")
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(Color.red)
        }
        .buttonStyle(.plain)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "doc.on.clipboard")
                .foregroundStyle(.secondary)
            Text("Clipboard History")
                .font(.system(size: 13, weight: .semibold))
            modeToggle
            Spacer()
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .font(.system(size: 11))
            TextField("Search", text: $model.query)
                .textFieldStyle(.plain)
                .frame(width: 96)
                .font(.system(size: 12))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .animation(.easeOut(duration: 0.12), value: model.optionHeld)
    }

    /// Visible Formatted | Plain switch. ⌥ temporarily forces Plain (shown lit).
    private var modeToggle: some View {
        HStack(spacing: 0) {
            modeSegment("Formatted", active: !model.effectivePlainForNormalPaste) {
                model.stickyPlain = false
            }
            modeSegment("Plain", active: model.effectivePlainForNormalPaste) {
                model.stickyPlain = true
            }
        }
        .background(Color.primary.opacity(0.08))
        .clipShape(Capsule())
        .help("Paste with or without formatting. Hold ⌥ to paste plain just once.")
    }

    private func modeSegment(_ title: String, active: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(active ? Color.orange : Color.clear)
                .foregroundStyle(active ? Color.white : Color.secondary)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var content: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    let items = model.filteredItems
                    if items.isEmpty {
                        emptyState
                            .padding(.top, 60)
                    } else {
                        ForEach(Array(items.enumerated()), id: \.element.id) { (idx, item) in
                            ClickRow(
                                selected: idx == model.selectedIndex,
                                canPlain: item.hasRichText,
                                onClick: { plain in
                                    model.selectedIndex = idx
                                    model.pasteSelected(plainText: plain, respectSticky: true)
                                },
                                onContextPaste: { plain in
                                    model.selectedIndex = idx
                                    model.pasteSelected(plainText: plain, respectSticky: false)
                                },
                                onDelete: {
                                    model.selectedIndex = idx
                                    model.deleteSelected()
                                }
                            ) {
                                ItemRow(item: item,
                                        selected: idx == model.selectedIndex,
                                        plainMode: model.effectivePlainForNormalPaste)
                            }
                            .id(item.id)
                        }
                    }
                }
                .padding(6)
            }
            .scrollIndicators(.visible)
            // Scroll the selection into view ONLY for keyboard navigation.
            // Mouse movement never triggers this (hover-select was removed).
            .onChange(of: model.keyboardNavTick) { _, _ in
                let items = model.filteredItems
                guard model.selectedIndex >= 0, model.selectedIndex < items.count else { return }
                withAnimation(.easeOut(duration: 0.08)) {
                    proxy.scrollTo(items[model.selectedIndex].id, anchor: .center)
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "tray")
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(.secondary)
            Text(model.query.isEmpty ? "Clipboard is empty" : "No matches")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var footer: some View {
        HStack(spacing: 9) {
            footerKey("↑↓", "Move")
            footerKey("↩", "Paste")
            footerKey("⌥↩", "Plain text", active: model.optionHeld)
            footerKey("⌘⌫", "Delete")
            footerKey("Esc", "Close")
            Spacer()
            Text("\(model.filteredItems.count)")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .animation(.easeOut(duration: 0.12), value: model.optionHeld)
    }

    private func footerKey(_ key: String, _ label: String, active: Bool = false) -> some View {
        HStack(spacing: 4) {
            Text(key)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(active ? Color.orange : Color.primary.opacity(0.08))
                .foregroundStyle(active ? Color.white : Color.primary)
                .clipShape(RoundedRectangle(cornerRadius: 3))
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(active ? Color.orange : .secondary)
        }
    }
}

struct ItemRow: View {
    let item: ClipboardItem
    let selected: Bool
    var plainMode: Bool = false

    var body: some View {
        HStack(spacing: 10) {
            iconView
                .frame(width: 44, height: 44)
                .background(Color.primary.opacity(0.05))
                .clipShape(RoundedRectangle(cornerRadius: 6))

            VStack(alignment: .leading, spacing: 2) {
                Text(headline)
                    .font(.system(size: 12))
                    .lineLimit(2)
                    .truncationMode(.tail)
                    .foregroundStyle(selected ? .white : .primary)
                Text(subhead)
                    .font(.system(size: 10))
                    .foregroundStyle(selected ? Color.white.opacity(0.8) : .secondary)
            }
            Spacer(minLength: 0)
            if item.hasRichText {
                formatBadge
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(selected ? Color.accentColor : Color.clear)
        )
    }

    /// Badge on rich-text rows. Normally a serif "Aa" (means "has formatting");
    /// while ⌥ is held it flips to an orange "PLAIN" pill so it's obvious the
    /// item will paste with its styling stripped.
    private var formatBadge: some View {
        Text(plainMode ? "PLAIN" : "Aa")
            .font(.system(size: 9, weight: .bold, design: plainMode ? .default : .serif))
            .foregroundStyle(plainMode ? Color.white : (selected ? Color.white.opacity(0.9) : .secondary))
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(
                Capsule().fill(
                    plainMode ? Color.orange
                              : (selected ? Color.white.opacity(0.25) : Color.primary.opacity(0.1)))
            )
    }

    @ViewBuilder
    private var iconView: some View {
        if let img = item.image {
            Image(nsImage: img)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 44, height: 44)
                .clipped()
        } else if item.hasFiles {
            Image(systemName: "doc.on.doc")
                .font(.system(size: 20, weight: .light))
                .foregroundStyle(.secondary)
        } else {
            Image(systemName: "text.alignleft")
                .font(.system(size: 20, weight: .light))
                .foregroundStyle(.secondary)
        }
    }

    private var headline: String {
        item.previewLine
    }

    private var subhead: String {
        let when = relativeTime(item.createdAt)
        switch item.kind {
        case .text:   return "Text · \(when)"
        case .image:  return "Image · \(when)"
        case .files:  return "Files · \(when)"
        case .other:  return when
        }
    }

    private func relativeTime(_ date: Date) -> String {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f.localizedString(for: date, relativeTo: Date())
    }
}
