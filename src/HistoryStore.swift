import Cocoa

/// In-memory + disk-backed clipboard history.
final class HistoryStore {
    static let shared = HistoryStore()

    private(set) var items: [ClipboardItem] = []
    private let maxItems = 200
    private let queue = DispatchQueue(label: "ClipboardHistory.store", qos: .utility)

    private var supportDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("ClipboardHistory", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var itemsDir: URL {
        let dir = supportDir.appendingPathComponent("items", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var indexURL: URL { supportDir.appendingPathComponent("index.json") }

    var onChange: (() -> Void)?

    private init() { load() }

    // MARK: - Mutation

    func add(_ item: ClipboardItem) {
        // Dedupe: if the new item matches the most recent one, just promote it.
        let sig = item.signature
        if let firstSig = items.first?.signature, firstSig == sig {
            return
        }
        // Remove any earlier copy with the same signature so the entry "rises" to top.
        items.removeAll { $0.signature == sig }
        items.insert(item, at: 0)
        if items.count > maxItems {
            let removed = items.suffix(items.count - maxItems)
            for r in removed { deleteFile(for: r) }
            items = Array(items.prefix(maxItems))
        }
        persistAsync()
        DispatchQueue.main.async { self.onChange?() }
    }

    func delete(_ item: ClipboardItem) {
        items.removeAll { $0.id == item.id }
        deleteFile(for: item)
        persistAsync()
        DispatchQueue.main.async { self.onChange?() }
    }

    func clearAll() {
        for item in items { deleteFile(for: item) }
        items.removeAll()
        persistAsync()
        DispatchQueue.main.async { self.onChange?() }
    }

    /// Promote item to most recent (after paste).
    func promote(_ item: ClipboardItem) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        let it = items.remove(at: idx)
        items.insert(it, at: 0)
        persistAsync()
        DispatchQueue.main.async { self.onChange?() }
    }

    // MARK: - Persistence

    private struct IndexEntry: Codable {
        let id: UUID
        let createdAt: Date
    }

    private func fileURL(for item: ClipboardItem) -> URL {
        itemsDir.appendingPathComponent("\(item.id.uuidString).json")
    }

    private func deleteFile(for item: ClipboardItem) {
        try? FileManager.default.removeItem(at: fileURL(for: item))
    }

    private func persistAsync() {
        let snapshot = items
        queue.async {
            let enc = JSONEncoder()
            enc.dateEncodingStrategy = .iso8601
            // Write index
            let index = snapshot.map { IndexEntry(id: $0.id, createdAt: $0.createdAt) }
            if let data = try? enc.encode(index) {
                try? data.write(to: self.indexURL, options: .atomic)
            }
            // Write each item if missing
            for item in snapshot {
                let url = self.fileURL(for: item)
                if !FileManager.default.fileExists(atPath: url.path) {
                    if let data = try? enc.encode(item) {
                        try? data.write(to: url, options: .atomic)
                    }
                }
            }
        }
    }

    private func load() {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: indexURL),
              let index = try? dec.decode([IndexEntry].self, from: data) else {
            return
        }
        var loaded: [ClipboardItem] = []
        for entry in index {
            let url = itemsDir.appendingPathComponent("\(entry.id.uuidString).json")
            if let d = try? Data(contentsOf: url),
               let item = try? dec.decode(ClipboardItem.self, from: d) {
                loaded.append(item)
            }
        }
        items = loaded
    }
}
