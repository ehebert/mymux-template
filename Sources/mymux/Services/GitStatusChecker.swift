import Foundation

final class GitStatusChecker {
    private var statuses: [UUID: GitStatus] = [:]
    private var watchedDirectories: [UUID: String] = [:]
    private var timer: DispatchSourceTimer?
    private let queue = DispatchQueue(label: "mymux.git-status", qos: .utility)

    func startPolling(for terminalId: UUID, at path: String) {
        watchedDirectories[terminalId] = path
    }

    func stopPolling(for terminalId: UUID) {
        watchedDirectories.removeValue(forKey: terminalId)
        statuses.removeValue(forKey: terminalId)
    }

    func start() {
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 2, repeating: 10)
        t.setEventHandler { [weak self] in self?.pollAll() }
        t.resume()
        timer = t
    }

    func stop() {
        timer?.cancel()
        timer = nil
    }

    func currentStatus(for terminalId: UUID) -> GitStatus? {
        statuses[terminalId]
    }

    // MARK: - Testing

    func pollAllForTesting() { pollAll() }

    // MARK: - Private

    private func pollAll() {
        for (id, path) in watchedDirectories {
            guard FileManager.default.fileExists(atPath: path) else { continue }
            if let status = queryGitStatus(at: path) {
                statuses[id] = status
                DispatchQueue.main.async {
                    NotificationCenter.default.post(
                        name: .gitStatusUpdated,
                        object: nil,
                        userInfo: ["terminalId": id, "status": status]
                    )
                }
                print("[GIT_STATUS] sessionId=\(id) dirty=\(status.isDirty) added=\(status.linesAdded) removed=\(status.linesRemoved) ahead=\(status.commitsAhead)")
            }
        }
    }

    private func queryGitStatus(at path: String) -> GitStatus? {
        let isDirty = run("git", args: ["-C", path, "status", "--porcelain"])
            .map { !$0.isEmpty } ?? false

        let diffOutput = run("git", args: ["-C", path, "diff", "--numstat", "HEAD"]) ?? ""
        let (added, removed) = parseDiff(diffOutput)

        let aheadOutput = run("git", args: ["-C", path, "rev-list", "--count", "@{u}..HEAD"]) ?? "0"
        let ahead = Int(aheadOutput.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0

        return GitStatus(isDirty: isDirty, linesAdded: added, linesRemoved: removed,
                         commitsAhead: ahead, lastChecked: Date())
    }

    private func run(_ command: String, args: [String]) -> String? {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        proc.arguments = [command] + args
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = Pipe()
        do {
            try proc.run()
            proc.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8)
        } catch {
            print("[GIT_ERROR] command=\(command) args=\(args) error=\(error)")
            return nil
        }
    }

    private func parseDiff(_ output: String) -> (added: Int, removed: Int) {
        var added = 0, removed = 0
        for line in output.components(separatedBy: "\n") {
            let parts = line.components(separatedBy: "\t")
            guard parts.count >= 2 else { continue }
            added += Int(parts[0]) ?? 0
            removed += Int(parts[1]) ?? 0
        }
        return (added, removed)
    }
}
