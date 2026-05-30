Clipboard History for macOS
===========================

A Windows-style clipboard history for your Mac. Press Control-V to bring up an
overlay of everything you've recently copied -- text, images, files, and
screenshots -- and click any item to paste it into whatever app you're using.


INSTALL
-------
1. Drag the "ClipboardHistory" icon onto the Applications folder shown in this
   window.

2. Open it once from your Applications folder.

   First launch only -- because this app isn't from the Mac App Store, macOS
   will say the developer "cannot be verified". To get past that:

     - Right-click (or Control-click) the app and choose Open, then click Open
       in the dialog.

     - If macOS still won't open it, go to:
         System Settings > Privacy & Security
       scroll to the bottom, click "Open Anyway", then open the app again.

     - If you instead see "app is damaged and can't be opened", open the
       Terminal app and paste this, then press Return:
         xattr -dr com.apple.quarantine /Applications/ClipboardHistory.app
       Then open the app again.

3. Grant Accessibility permission when asked.

   THIS STEP IS REQUIRED. It's what lets the app paste the item you pick into
   your current app. macOS blocks this for every app until you allow it -- it
   is not optional and no clipboard manager can work without it.

     System Settings > Privacy & Security > Accessibility
       -> turn ON the switch next to "ClipboardHistory".


HOW TO USE
----------
  - Copy things the normal way (Command-C). Take screenshots with
    Shift-Command-4 (they save to your Desktop and get captured automatically).

  - Press Control-V to open the clipboard history overlay.

  - Click any item -- it gets pasted into wherever your cursor was.

  - Start typing to search. Use the Up/Down arrows to move, Return to paste,
    Escape to close.

  - A clipboard icon lives in your menu bar. Use it to Clear History or Quit.

  - The app starts automatically when you log in.


REMOVING IT
-----------
  Quit it from the menu-bar icon, drag ClipboardHistory from Applications to the
  Trash, and turn it off under System Settings > General > Login Items.


Requires macOS 14 (Sonoma) or later. Works on Apple Silicon and Intel Macs.
