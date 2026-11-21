import AppKit

/// Brings the main window back when the user clicks the Dock icon / relaunches
/// the app after closing the window (the app keeps running in the menu bar).
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Set by ContentView once SwiftUI hands us `openWindow`.
    static var openMainWindow: (() -> Void)?

    static func showMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        if let w = NSApp.windows.first(where: { $0.title == "Temp Monitor" }) {
            if w.isMiniaturized { w.deminiaturize(nil) }
            w.makeKeyAndOrderFront(nil)
        } else {
            openMainWindow?()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { Self.showMainWindow() }
        return true
    }
}
