import Foundation

enum ClaudeCommandBuilder {
    static let claudeExecutable = "claude"

    static func buildNewSession(
        console: Console,
        track: WorkTrack,
        mcpConfigPath: String,
        systemPrompt: String
    ) -> (command: String, args: [String]) {
        var args = [
            "--worktree", console.worktreeName,
            "--mcp-config", mcpConfigPath,
            "--allowedTools", "mcp__mymux__*",
            "--system-prompt", systemPrompt,
        ]
        return (claudeExecutable, args)
    }

    static func buildRestartSession(
        console: Console,
        track: WorkTrack,
        mcpConfigPath: String,
        systemPrompt: String
    ) -> (command: String, args: [String]) {
        let args = [
            "--continue",
            "--worktree", console.worktreeName,
            "--mcp-config", mcpConfigPath,
            "--allowedTools", "mcp__mymux__*",
            "--system-prompt", systemPrompt,
        ]
        return (claudeExecutable, args)
    }

    static func buildSystemPrompt(for console: Console, track: WorkTrack) -> String {
        var parts = [
            "You are running in mymux, a multi-session orchestrator.",
            "Track: \(track.name). Session: \(console.name).",
            "FIRST ACTION: Call set_working_directory with your actual working directory path.",
            "Use log_activity to record progress milestones and decisions.",
            "Use notify_user when you complete significant work or encounter blockers.",
            "Use request_user_input when you need a decision that cannot be inferred.",
            "Use set_terminal_title to update your session name as your task evolves.",
        ]
        if !track.contextNotes.isEmpty {
            parts.append("Context: \(track.contextNotes)")
        }
        return parts.joined(separator: " ")
    }
}
