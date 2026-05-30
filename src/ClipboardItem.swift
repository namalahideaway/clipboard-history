import Cocoa

/// One captured clipboard entry. We store every pasteboard type the source
/// provided, so that pasting later round-trips rich content (RTF, HTML,
/// images, file refs, etc.) byte-for-byte.
final class ClipboardItem: Codable, Identifiable {
    let id: UUID
    let createdAt: Date
    /// UTI / pasteboard-type string → raw bytes.
    let representations: [String: Data]

    init(id: UUID = UUID(), createdAt: Date = Date(), representations: [String: Data]) {
        self.id = id
        self.createdAt = createdAt
        self.representations = representations
    }

    // MARK: - Derived view helpers

    enum Kind: String, Codable {
        case text
        case image
        case files
        case other
    }

    var kind: Kind {
        if hasImage { return .image }
        if hasFiles { return .files }
        if hasText { return .text }
        return .other
    }

    var hasText: Bool {
        representations[NSPasteboard.PasteboardType.string.rawValue] != nil
    }

    var hasImage: Bool {
        for t in Self.imageTypes {
            if representations[t] != nil { return true }
        }
        return false
    }

    var hasFiles: Bool {
        representations[NSPasteboard.PasteboardType.fileURL.rawValue] != nil
    }

    var plainText: String? {
        guard let data = representations[NSPasteboard.PasteboardType.string.rawValue] else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Pasteboard types that carry formatting (styling, fonts, colors, links).
    static let richTextTypes: [String] = [
        NSPasteboard.PasteboardType.rtf.rawValue,    // public.rtf
        NSPasteboard.PasteboardType.rtfd.rawValue,   // com.apple.flat-rtfd
        NSPasteboard.PasteboardType.html.rawValue,   // public.html
        "public.rtfd",
    ]

    /// True when this item carries styled text in addition to (or instead of)
    /// a plain string — i.e. pasting it normally would bring formatting along.
    var hasRichText: Bool {
        Self.richTextTypes.contains { representations[$0] != nil }
    }

    /// Best-effort plain string for this item: the raw .string if present,
    /// otherwise derived by stripping styling from the RTF/HTML payload.
    var plainTextString: String? {
        if let s = plainText { return s }
        if let rtf = representations[NSPasteboard.PasteboardType.rtf.rawValue],
           let attr = try? NSAttributedString(
               data: rtf,
               options: [.documentType: NSAttributedString.DocumentType.rtf],
               documentAttributes: nil) {
            return attr.string
        }
        if let html = representations[NSPasteboard.PasteboardType.html.rawValue],
           let attr = try? NSAttributedString(
               data: html,
               options: [.documentType: NSAttributedString.DocumentType.html],
               documentAttributes: nil) {
            return attr.string
        }
        return nil
    }

    var image: NSImage? {
        for t in Self.imageTypes {
            if let data = representations[t], let img = NSImage(data: data) {
                return img
            }
        }
        return nil
    }

    var fileURLs: [URL] {
        // The pasteboard often has one fileURL per item; we store all by joining
        // them in a newline-separated blob. We also handle the multi-item case
        // separately in the monitor by concatenating.
        guard let data = representations[NSPasteboard.PasteboardType.fileURL.rawValue],
              let str = String(data: data, encoding: .utf8) else { return [] }
        return str
            .split(separator: "\n")
            .compactMap { URL(string: String($0)) }
    }

    /// Short preview string for list display.
    var previewLine: String {
        if let txt = plainText {
            let trimmed = txt.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "(whitespace)" : trimmed
        }
        if hasImage {
            if let img = image {
                let w = Int(img.size.width)
                let h = Int(img.size.height)
                return "Image — \(w)×\(h)"
            }
            return "Image"
        }
        if hasFiles {
            let urls = fileURLs
            if urls.count == 1 { return urls[0].lastPathComponent }
            return "\(urls.count) files"
        }
        return "Clipboard item"
    }

    static let imageTypes: [String] = [
        NSPasteboard.PasteboardType.png.rawValue,
        NSPasteboard.PasteboardType.tiff.rawValue,
        "public.jpeg",
        "public.heic",
    ]

    /// Stable signature used to dedupe identical consecutive copies.
    var signature: String {
        // Hash the union of string + image bytes. Cheap and good-enough.
        if let txt = plainText { return "t:\(txt.hashValue)" }
        for t in Self.imageTypes {
            if let data = representations[t] {
                return "i:\(t):\(data.count):\(data.prefix(64).hashValue)"
            }
        }
        if hasFiles { return "f:\(fileURLs.map { $0.path }.joined(separator: "|"))" }
        return "o:\(representations.keys.sorted().joined(separator: ","))"
    }
}
