import AppKit

final class SessionManager {
    private let store: SQLiteStore
    private let notificationManager: NotificationManager
    private let gitStatusChecker: GitStatusChecker

    var terminalViews: [UUID: TerminalContainerView] = [:]
    var workingDirectories: [UUID: String] = [:]

    init(store: SQLiteStore, notificationManager: NotificationManager, gitStatusChecker: GitStatusChecker) {
        self.store = store
        self.notificationManager = notificationManager
        self.gitStatusChecker = gitStatusChecker
    }

    // MARK: - Spawn

    func spawnSession(for console: Console, track: WorkTrack) throws {
        let mcpConfigPath = try MCPConfigGenerator.generateConfig(for: console)
        let systemPrompt = ClaudeCommandBuilder.buildSystemPrompt(for: console, track: track)
        let (cmd, args) = ClaudeCommandBuilder.buildNewSession(
            console: console, track: track, mcpConfigPath: mcpConfigPath, systemPrompt: systemPrompt
        )

        let container = TerminalContainerView(consoleId: console.id)
        container.onStatusChange = { [weak self] status in
            self?.handleStatusChange(status, for: console, track: track)
        }

        // Verify claude CLI is on PATH before spawning
        if !claudeCLIExists() {
            print("[SESSION_ERROR] sessionId=\(console.id) claude CLI not found")
            DispatchQueue.main.async {
                let alert = NSAlert()
                alert.messageText = "claude CLI not found"
                alert.informativeText = "Install the Claude Code CLI and restart the session."
                alert.alertStyle = .warning
                alert.runModal()
            }
            try store.updateConsoleRuntimeStatus(.suspended, for: console.id)
            return
        }

        let workDir = track.repoPath ?? FileManager.default.homeDirectoryForCurrentUser.path
        container.startProcess(
            command: "/bin/zsh",
            args: ["-l", "-c", "cd \"\(workDir)\" && \(cmd) \(args.joined(separator: " "))"],
            environment: [:]
        )

        terminalViews[console.id] = container
        try store.updateConsoleRuntimeStatus(.live, for: console.id)
        print("[SESSION] sessionId=\(console.id) op=spawned worktree=\(console.worktreeName)")
    }

    // MARK: - Restart

    func restartSession(console: Console, track: WorkTrack) throws {
        terminalViews[console.id]?.terminate()
        terminalViews.removeValue(forKey: console.id)

        let mcpConfigPath = try MCPConfigGenerator.generateConfig(for: console)
        let systemPrompt = ClaudeCommandBuilder.buildSystemPrompt(for: console, track: track)
        let (cmd, args) = ClaudeCommandBuilder.buildRestartSession(
            console: console, track: track, mcpConfigPath: mcpConfigPath, systemPrompt: systemPrompt
        )

        let container = TerminalContainerView(consoleId: console.id)
        container.onStatusChange = { [weak self] status in
            self?.handleStatusChange(status, for: console, track: track)
        }

        let workDir = track.repoPath ?? FileManager.default.homeDirectoryForCurrentUser.path
        container.startProcess(
            command: "/bin/zsh",
            args: ["-l", "-c", "cd \"\(workDir)\" && \(cmd) \(args.joined(separator: " "))"],
            environment: [:]
        )

        terminalViews[console.id] = container
        try store.updateConsoleRuntimeStatus(.live, for: console.id)
        print("[SESSION] sessionId=\(console.id) op=restarted worktree=\(console.worktreeName)")
    }

    // MARK: - Remove

    func removeSession(id: UUID) {
        terminalViews[id]?.terminate()
        terminalViews.removeValue(forKey: id)
        workingDirectories.removeValue(forKey: id)
        gitStatusChecker.stopPolling(for: id)
        do {
            try store.deleteConsole(id: id)
        } catch {
            print("[DB_ERROR] op=deleteConsole id=\(id) error=\(error)")
        }
        print("[SESSION] sessionId=\(id) op=removed")
    }

    func suspendAllLiveSessions() throws {
        for (id, container) in terminalViews {
            container.terminate()
            print("[STATE_CHANGE] sessionId=\(id) to=suspended ts=\(ISO8601DateFormatter().string(from: Date()))")
        }
        terminalViews.removeAll()
        try store.suspendAllLiveConsoles()
    }

    // MARK: - Working directory

    func setWorkingDirectory(_ path: String, for terminalId: UUID) {
        workingDirectories[terminalId] = path
        gitStatusChecker.startPolling(for: terminalId, at: path)
        print("[SET_WD] sessionId=\(terminalId) path=\(path)")
    }

    // MARK: - Private

    private func claudeCLIExists() -> Bool {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        proc.arguments = ["which", "claude"]
        proc.standardOutput = Pipe()
        proc.standardError = Pipe()
        do {
            try proc.run()
            proc.waitUntilExit()
            return proc.terminationStatus == 0
        } catch {
            return false
        }
    }

    private func handleStatusChange(_ status: DisplayStatus, for console: Console, track: WorkTrack) {
        if case .waiting = status {
            notificationManager.notifyWaiting(
                consoleName: console.name,
                trackName: track.name,
                sessionId: console.id
            )
            NotificationCenter.default.post(
                name: .consoleStatusChanged,
                object: nil,
                userInfo: ["consoleId": console.id, "status": status]
            )
        } else {
            NotificationCenter.default.post(
                name: .consoleStatusChanged,
                object: nil,
                userInfo: ["consoleId": console.id, "status": status]
            )
        }
    }
}

extension Notification.Name {
    static let consoleStatusChanged = Notification.Name("mymux.consoleStatusChanged")
    static let consoleWorktreeUpdated = Notification.Name("mymux.consoleWorktreeUpdated")
    static let gitStatusUpdated = Notification.Name("mymux.gitStatusUpdated")
}
