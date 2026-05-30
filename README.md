# Clipboard History for macOS

A Windows-style clipboard history for the Mac. Press **⌃V (Control-V)** to open an
overlay of everything you've recently copied — text, rich text, images, files, and
screenshots — and click any item to paste it into whatever app you're using.

It lives in the menu bar, starts at login, and keeps your history across reboots.

> Why Control-V? On macOS, **⌘V** is the system paste — hijacking it would break
> pasting everywhere. **⌃V** is the Mac analogue of Windows' **Win+V**: a separate,
> conflict-free shortcut.

## Features

- **⌃V overlay** with your recent clipboard items, newest first
- **Click to paste** straight into the focused app (synthesizes ⌘V)
- **Plain-text paste**, three ways:
  - a **Formatted | Plain** toggle in the overlay
  - **right-click → Paste as Plain Text**
  - hold **⌥ Option** while selecting for a one-off plain paste
- **Every format preserved** — RTF/HTML/images round-trip byte-for-byte
- **Screenshots auto-captured** — anything saved to your Desktop (⌘⇧4) shows up
- **Search** your history; **↑/↓** to navigate, **Return** to paste, **Esc** to close
- **Disk-backed history** (200 items) that survives restarts
- Respects password managers (ignores `org.nspasteboard.ConcealedType` / transient pasteboards)

## Requirements

- macOS 14 (Sonoma) or later
- Apple Silicon or Intel (the release binary is universal)

## Install (prebuilt)

Grab the latest `ClipboardHistory-x.y.dmg` from
[**Releases**](../../releases), open it, and drag the app to Applications.

First launch: because the app isn't notarized by Apple, macOS will say the developer
"cannot be verified." Right-click the app → **Open** → **Open**. If it's stubborn:

```sh
xattr -dr com.apple.quarantine /Applications/ClipboardHistory.app
```

Then grant **Accessibility** permission when asked
(System Settings → Privacy & Security → Accessibility). This is required — it's what
lets the app paste into other apps; macOS blocks it for every app until you allow it.

## Build from source

```sh
git clone <this-repo>
cd ClipboardHistory
./build.sh           # compiles + assembles ClipboardHistory.app into build/
./make-dmg.sh        # builds a universal, shippable DMG in ~/Downloads
```

Requires the Swift toolchain (Xcode or Command Line Tools).

## How it works

| Piece | File |
|------|------|
| Clipboard polling + capture | `src/ClipboardMonitor.swift` |
| Disk-backed history store | `src/HistoryStore.swift` |
| Screenshot folder watcher | `src/ScreenshotWatcher.swift` |
| Global ⌃V hotkey (Carbon) | `src/HotKey.swift` |
| Pasteboard write + synthesized ⌘V | `src/Paster.swift` |
| Overlay window (borderless panel) | `src/OverlayWindow.swift` |
| Overlay UI (SwiftUI) | `src/OverlayView.swift` |
| AppKit-backed clickable rows | `src/ClickRow.swift` |
| Menu bar + lifecycle | `src/AppDelegate.swift` |

## License

MIT — see [LICENSE](LICENSE).
