import Cocoa

/// Watches the macOS screenshot save location (Desktop by default) for newly
/// created image files and adds each one to the clipboard history. This
/// covers the default ⌘⇧3 / ⌘⇧4 shortcuts that save to a file rather than
/// the clipboard.
final class ScreenshotWatcher {
    static let shared = ScreenshotWatcher()

    private var source: DispatchSourceFileSystemObject?
    private var watchedDir: URL?
    private var fd: Int32 = -1
    private var seen: Set<String> = []

    /// Read the user-configured screenshot location, defaulting to ~/Desktop.
    private var screenshotDir: URL {
        if let loc = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location"),
           !loc.isEmpty {
            return URL(fileURLWithPath: (loc as NSString).expandingTildeInPath)
        }
        return FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]
    }

    func start() {
        let dir = screenshotDir
        Log.info("ScreenshotWatcher watching \(dir.path)")

        // IMPORTANT: enumerating the screenshot dir (usually ~/Desktop) can
        // trigger a macOS "Files & Folders" privacy prompt and BLOCK on it.
        // Never do that on the main thread or it freezes app launch (and the
        // global hotkey). All filesystem work happens on a background queue.
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }

            // Seed: only react to files created AFTER we start.
            if let existing = try? FileManager.default.contentsOfDirectory(atPath: dir.path) {
                self.seen = Set(existing)
            }

            // Watch the directory for new files via DispatchSource.
            let f = open(dir.path, O_EVTONLY)
            guard f >= 0 else {
                Log.info("ScreenshotWatcher open() failed for \(dir.path) — Desktop access maybe denied")
                return
            }
            self.fd = f

            let src = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: f,
                eventMask: .write,
                queue: .global(qos: .utility)
            )
            src.setEventHandler { [weak self] in self?.scan() }
            src.setCancelHandler { [weak self] in
                if let fd = self?.fd, fd >= 0 { close(fd) }
                self?.fd = -1
            }
            src.resume()
            self.source = src
            self.watchedDir = dir
            Log.info("ScreenshotWatcher armed")
        }
    }

    func stop() {
        source?.cancel()
        source = nil
    }

    private func scan() {
        guard let dir = watchedDir else { return }
        guard let entries = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return }
        let current = Set(entries)
        let newOnes = current.subtracting(seen)
        seen = current
        for name in newOnes {
            // Only treat image files as screenshots.
            let lower = name.lowercased()
            guard lower.hasSuffix(".png") || lower.hasSuffix(".jpg") || lower.hasSuffix(".jpeg") || lower.hasSuffix(".heic") else { continue }
            // Match macOS screenshot naming OR any image dropped into the
            // directory; we keep both since user might rename.
            let url = dir.appendingPathComponent(name)

            // Defer a moment so the file finishes being written.
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.3) {
                self.importImage(at: url)
            }
        }
    }

    private func importImage(at url: URL) {
        guard let data = try? Data(contentsOf: url) else {
            Log.info("ScreenshotWatcher: failed to read \(url.path)")
            return
        }
        // Choose the UTI based on extension.
        let ext = url.pathExtension.lowercased()
        var typeKey: String = NSPasteboard.PasteboardType.png.rawValue
        switch ext {
        case "png":  typeKey = NSPasteboard.PasteboardType.png.rawValue
        case "tiff": typeKey = NSPasteboard.PasteboardType.tiff.rawValue
        case "jpg", "jpeg": typeKey = "public.jpeg"
        case "heic": typeKey = "public.heic"
        default: break
        }

        // Also add a fileURL representation so pasting drops a file ref where supported.
        var reps: [String: Data] = [typeKey: data]
        if let urlData = url.absoluteString.data(using: .utf8) {
            reps[NSPasteboard.PasteboardType.fileURL.rawValue] = urlData
        }

        let item = ClipboardItem(representations: reps)
        Log.info("ScreenshotWatcher imported \(url.lastPathComponent) bytes=\(data.count)")
        HistoryStore.shared.add(item)
    }
}
