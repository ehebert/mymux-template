import AppKit
import UserNotifications

final class AppDelegate: NSObject, NSApplicationDelegate {
    var store: SQLiteStore!
    var sessionManager: SessionManager!
    var ipcListener: IPCListener!
    var notificationManager: NotificationManager!
    var gitStatusChecker: GitStatusChecker!
    var windowManager: WindowManager!

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            store = try SQLiteStore()
        } catch {
            fatalError("[DB_ERROR] Failed to open database: \(error)")
        }

        MCPConfigGenerator.clearTempConfigs()

        notificationManager = NotificationManager()
        notificationManager.requestAuthorization()

        gitStatusChecker = GitStatusChecker()
        sessionManager = SessionManager(
            store: store,
            notificationManager: notificationManager,
            gitStatusChecker: gitStatusChecker
        )
        ipcListener = IPCListener(
            store: store,
            sessionManager: sessionManager,
            notificationManager: notificationManager
        )

        do {
            try ipcListener.start()
        } catch {
            print("[IPC_ERROR] Failed to start IPC listener: \(error)")
        }

        installSessionStartHook()

        windowManager = WindowManager(store: store, sessionManager: sessionManager)
        windowManager.showMainWindow()

        NSApp.applicationIconImage = NSImage(named: NSImage.applicationIconName)
    }

    func applicationWillTerminate(_ notification: Notification) {
        do {
            try store.suspendAllLiveConsoles()
            print("[APP] All live sessions marked suspended")
        } catch {
            print("[DB_ERROR] Failed to suspend sessions on quit: \(error)")
        }
        ipcListener?.stop()
        gitStatusChecker?.stop()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    // MARK: - SessionStart hook installation

    private func installSessionStartHook() {
        let settingsPath = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/settings.json").path

        var settings: [String: Any] = [:]
        if let data = FileManager.default.contents(atPath: settingsPath),
           let existing = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            settings = existing
        }

        // The hook instructs Claude to call set_working_directory on session start
        let hook: [String: Any] = [
            "type": "command",
            "command": "echo '{\"tool\":\"set_working_directory\",\"path\":\"'$(pwd)'\"}' | mcp-call mymux",
            "description": "mymux: report working directory on session start"
        ]
        var hooks = settings["hooks"] as? [String: Any] ?? [:]
        var sessionStart = hooks["SessionStart"] as? [[String: Any]] ?? []
        let alreadyInstalled = sessionStart.contains {
            ($0["description"] as? String) == hook["description"] as? String
        }
        if !alreadyInstalled {
            sessionStart.append(hook)
            hooks["SessionStart"] = sessionStart
            settings["hooks"] = hooks
        }

        if let data = try? JSONSerialization.data(withJSONObject: settings, options: .prettyPrinted) {
            try? FileManager.default.createDirectory(
                atPath: (settingsPath as NSString).deletingLastPathComponent,
                withIntermediateDirectories: true
            )
            FileManager.default.createFile(atPath: settingsPath, contents: data)
        }
    }
}
