import Cocoa
import ApplicationServices

// Instant, side-effect-free trust probe (no UI, no file access). Used to poll
// for the Accessibility grant without relaunching the GUI app.
if CommandLine.arguments.contains("--checktrust") {
    print(AXIsProcessTrusted() ? "TRUSTED" : "UNTRUSTED")
    exit(0)
}

// Headless self-test paths (do not start the full GUI app).
if CommandLine.arguments.contains(where: { $0.hasPrefix("--selftest") }) {
    SelfTest.run()
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
