import Foundation

/// Trivial file logger; writes to /tmp/clipboard-history.log so we can
/// diagnose interactive behavior without a debugger attached.
enum Log {
    static let path = "/tmp/clipboard-history.log"
    private static let queue = DispatchQueue(label: "ClipboardHistory.log")
    private static let fmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()

    static func info(_ msg: String) {
        let now = Date()
        queue.async {
            // Build the line INSIDE the serial queue so the non-thread-safe
            // DateFormatter is only ever touched from one thread.
            let line = "[\(fmt.string(from: now))] \(msg)\n"
            if let data = line.data(using: .utf8) {
                if let h = FileHandle(forWritingAtPath: path) {
                    h.seekToEndOfFile()
                    h.write(data)
                    try? h.close()
                } else {
                    try? data.write(to: URL(fileURLWithPath: path))
                }
            }
        }
    }
}
