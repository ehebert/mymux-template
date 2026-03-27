import AppKit

final class WindowManager {
    private let store: SQLiteStore
    private let sessionManager: SessionManager
    private var window: NSWindow?
    private var splitViewController: MainSplitViewController?

    init(store: SQLiteStore, sessionManager: SessionManager) {
        self.store = store
        self.sessionManager = sessionManager
    }

    func showMainWindow() {
        let split = MainSplitViewController(store: store, sessionManager: sessionManager)
        self.splitViewController = split

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1200, height: 800),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        win.minSize = NSSize(width: 800, height: 600)
        win.contentViewController = split
        win.setFrameAutosaveName("mymux.mainWindow")
        win.center()
        win.makeKeyAndOrderFront(nil)
        self.window = win
    }
}
