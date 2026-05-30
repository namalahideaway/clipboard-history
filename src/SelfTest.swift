import Cocoa
import Carbon.HIToolbox

/// Headless self-tests. Two modes:
///   --selftest [MARKER...]   exercises the real paste engine into TextEdit.
///   --selftest-plain         verifies plain-text-only stripping of formatting.
enum SelfTest {
    static func run() -> Never {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)

        if CommandLine.arguments.contains("--selftest-plain") {
            runPlainTextCheck()
        } else {
            runPasteIntoTextEdit()
        }
        exit(0)
    }

    // MARK: - Verify plain-text stripping (deterministic, no UI needed)

    private static func runPlainTextCheck() {
        func err(_ s: String) { FileHandle.standardError.write((s + "\n").data(using: .utf8)!) }

        // Build a rich item: bold RTF + a matching plain string.
        let attr = NSAttributedString(string: "Hello World",
                                      attributes: [.font: NSFont.boldSystemFont(ofSize: 14)])
        let rtfData = attr.rtf(from: NSRange(location: 0, length: attr.length),
                               documentAttributes: [:]) ?? Data()
        let richItem = ClipboardItem(representations: [
            NSPasteboard.PasteboardType.rtf.rawValue: rtfData,
            NSPasteboard.PasteboardType.string.rawValue: Data("Hello World".utf8),
        ])

        // 1. plainTextOnly=true → only .string, no .rtf
        Paster.writeToPasteboard(richItem, plainTextOnly: true)
        let tPlain = NSPasteboard.general.types ?? []
        let plainOK = tPlain.contains(.string) && !tPlain.contains(.rtf)
            && NSPasteboard.general.string(forType: .string) == "Hello World"
        err("plain-only: string=\(tPlain.contains(.string)) rtf=\(tPlain.contains(.rtf)) -> \(plainOK ? "PASS" : "FAIL")")

        // 2. plainTextOnly=false → both .string and .rtf preserved
        Paster.writeToPasteboard(richItem, plainTextOnly: false)
        let tFull = NSPasteboard.general.types ?? []
        let fullOK = tFull.contains(.string) && tFull.contains(.rtf)
        err("formatted:  string=\(tFull.contains(.string)) rtf=\(tFull.contains(.rtf)) -> \(fullOK ? "PASS" : "FAIL")")

        // 3. rich-only item (no .string) → plain text derived from RTF
        let richOnly = ClipboardItem(representations: [NSPasteboard.PasteboardType.rtf.rawValue: rtfData])
        Paster.writeToPasteboard(richOnly, plainTextOnly: true)
        let tDerived = NSPasteboard.general.types ?? []
        let derivedOK = tDerived.contains(.string) && !tDerived.contains(.rtf)
            && NSPasteboard.general.string(forType: .string) == "Hello World"
        err("derived:    string=\(tDerived.contains(.string)) rtf=\(tDerived.contains(.rtf)) -> \(derivedOK ? "PASS" : "FAIL")")

        err((plainOK && fullOK && derivedOK) ? "ALL_PLAIN_TESTS_PASS" : "PLAIN_TESTS_FAILED")
    }

    // MARK: - Real paste into TextEdit (validates the synthesized-⌘V path)

    private static func runPasteIntoTextEdit() {
        let trusted = AXIsProcessTrusted()
        Log.info("selftest: trusted=\(trusted)")
        FileHandle.standardError.write("selftest: trusted=\(trusted)\n".data(using: .utf8)!)

        let marker = CommandLine.arguments.last.flatMap { $0.hasPrefix("MARKER") ? $0 : nil } ?? "SELFTEST_MARKER"

        if let te = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.TextEdit").first {
            te.activate(options: [.activateAllWindows])
        }
        Thread.sleep(forTimeInterval: 0.6)

        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(marker, forType: .string)
        Thread.sleep(forTimeInterval: 0.25)

        Paster.sendPaste()
        Log.info("selftest: sent paste of \(marker)")
        Thread.sleep(forTimeInterval: 0.6)
    }
}
