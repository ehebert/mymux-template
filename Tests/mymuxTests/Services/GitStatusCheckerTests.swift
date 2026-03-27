import XCTest
@testable import mymux

final class GitStatusCheckerTests: XCTestCase {
    var tempDir: URL!
    let checker = GitStatusChecker()

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("mymux-git-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        run("git", args: ["init"], at: tempDir)
        run("git", args: ["config", "user.email", "test@test.com"], at: tempDir)
        run("git", args: ["config", "user.name", "Test"], at: tempDir)
        // Initial commit so HEAD exists
        let readme = tempDir.appendingPathComponent("README.md")
        try "init".write(to: readme, atomically: true, encoding: .utf8)
        run("git", args: ["add", "."], at: tempDir)
        run("git", args: ["commit", "-m", "init"], at: tempDir)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDir)
    }

    func testCleanRepoIsDirtyFalse() {
        let id = UUID()
        checker.startPolling(for: id, at: tempDir.path)
        checker.pollAllForTesting()
        let status = checker.currentStatus(for: id)
        XCTAssertNotNil(status)
        XCTAssertFalse(status!.isDirty)
        XCTAssertEqual(status!.linesAdded, 0)
        XCTAssertEqual(status!.linesRemoved, 0)
    }

    func testDirtyRepoIsDirtyTrue() throws {
        let id = UUID()
        let newFile = tempDir.appendingPathComponent("dirty.txt")
        try "change".write(to: newFile, atomically: true, encoding: .utf8)
        checker.startPolling(for: id, at: tempDir.path)
        checker.pollAllForTesting()
        let status = checker.currentStatus(for: id)
        XCTAssertNotNil(status)
        XCTAssertTrue(status!.isDirty)
    }

    func testLinesAddedAndRemoved() throws {
        // Commit a file with 5 lines
        let file = tempDir.appendingPathComponent("lines.txt")
        try (1...5).map { "line \($0)" }.joined(separator: "\n")
            .write(to: file, atomically: true, encoding: .utf8)
        run("git", args: ["add", "."], at: tempDir)
        run("git", args: ["commit", "-m", "add lines"], at: tempDir)

        // Modify: replace content with 3 lines (removes 5, adds 3)
        try (1...3).map { "new \($0)" }.joined(separator: "\n")
            .write(to: file, atomically: true, encoding: .utf8)

        let id = UUID()
        checker.startPolling(for: id, at: tempDir.path)
        checker.pollAllForTesting()
        let status = checker.currentStatus(for: id)
        XCTAssertNotNil(status)
        XCTAssertTrue(status!.isDirty)
        XCTAssertGreaterThan(status!.linesAdded, 0)
        XCTAssertGreaterThan(status!.linesRemoved, 0)
    }

    func testMissingDirectorySkipsGracefully() {
        let id = UUID()
        checker.startPolling(for: id, at: "/nonexistent/path/does/not/exist")
        checker.pollAllForTesting()
        // Should not crash and status should remain nil
        XCTAssertNil(checker.currentStatus(for: id))
    }

    func testStopPollingClearsStatus() {
        let id = UUID()
        checker.startPolling(for: id, at: tempDir.path)
        checker.pollAllForTesting()
        XCTAssertNotNil(checker.currentStatus(for: id))
        checker.stopPolling(for: id)
        XCTAssertNil(checker.currentStatus(for: id))
    }

    // MARK: - Helpers

    @discardableResult
    private func run(_ command: String, args: [String], at url: URL) -> String {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        proc.arguments = [command] + args
        proc.currentDirectoryURL = url
        proc.standardOutput = Pipe()
        proc.standardError = Pipe()
        try? proc.run()
        proc.waitUntilExit()
        return ""
    }
}
