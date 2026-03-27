import XCTest
@testable import mymux

final class ClaudeCommandBuilderTests: XCTestCase {
    let track = WorkTrack(name: "Feature A", repoPath: "/tmp/repo")
    let console = Console(trackId: UUID(), name: "Auth Refactor", worktreeName: "auth-refactor")

    func testNewSessionArgs() {
        let (cmd, args) = ClaudeCommandBuilder.buildNewSession(
            console: console, track: track, mcpConfigPath: "/tmp/mcp.json", systemPrompt: "Test"
        )
        XCTAssertEqual(cmd, "claude")
        XCTAssertTrue(args.contains("--worktree"))
        XCTAssertTrue(args.contains("auth-refactor"))
        XCTAssertTrue(args.contains("--mcp-config"))
        XCTAssertTrue(args.contains("/tmp/mcp.json"))
        XCTAssertFalse(args.contains("--continue"))
    }

    func testRestartSessionHasContinueFlag() {
        let (cmd, args) = ClaudeCommandBuilder.buildRestartSession(
            console: console, track: track, mcpConfigPath: "/tmp/mcp.json", systemPrompt: "Test"
        )
        XCTAssertEqual(cmd, "claude")
        XCTAssertTrue(args.contains("--continue"))
        XCTAssertTrue(args.contains("--worktree"))
        XCTAssertTrue(args.contains("auth-refactor"))
    }

    func testSystemPromptContainsTrackAndConsoleName() {
        let prompt = ClaudeCommandBuilder.buildSystemPrompt(for: console, track: track)
        XCTAssertTrue(prompt.contains("Feature A"))
        XCTAssertTrue(prompt.contains("Auth Refactor"))
        XCTAssertTrue(prompt.contains("set_working_directory"))
    }

    func testSystemPromptIncludesContextNotes() {
        var trackWithNotes = track
        trackWithNotes.contextNotes = "Focus on security"
        let prompt = ClaudeCommandBuilder.buildSystemPrompt(for: console, track: trackWithNotes)
        XCTAssertTrue(prompt.contains("Focus on security"))
    }
}
