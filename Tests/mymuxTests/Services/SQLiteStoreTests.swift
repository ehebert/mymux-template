import XCTest
import GRDB
@testable import mymux

final class SQLiteStoreTests: XCTestCase {
    var store: SQLiteStore!

    override func setUpWithError() throws {
        // Use in-memory database for tests
        store = try SQLiteStore(path: ":memory:")
    }

    // MARK: - WorkTrack

    func testInsertAndFetchTrack() throws {
        let track = WorkTrack(name: "Feature A", repoPath: "/tmp/repo")
        try store.insertTrack(track)
        let all = try store.fetchAllActiveTracks()
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all.first?.name, "Feature A")
    }

    func testDeleteTrackCascadesConsoles() throws {
        let track = WorkTrack(name: "To Delete")
        try store.insertTrack(track)

        let console = Console(trackId: track.id, name: "Console 1", worktreeName: "console-1")
        try store.insertConsole(console)

        try store.deleteTrack(id: track.id)

        let remaining = try store.fetchConsoles(for: track.id)
        XCTAssertTrue(remaining.isEmpty)
    }

    // MARK: - Console

    func testInsertAndFetchConsoles() throws {
        let track = WorkTrack(name: "Track B")
        try store.insertTrack(track)

        let c1 = Console(trackId: track.id, name: "C1", worktreeName: "c1")
        let c2 = Console(trackId: track.id, name: "C2", worktreeName: "c2")
        try store.insertConsole(c1)
        try store.insertConsole(c2)

        let fetched = try store.fetchConsoles(for: track.id)
        XCTAssertEqual(fetched.count, 2)
    }

    func testUpdateConsoleName() throws {
        let track = WorkTrack(name: "Track")
        try store.insertTrack(track)
        let console = Console(trackId: track.id, name: "Old Name", worktreeName: "old-name")
        try store.insertConsole(console)

        try store.updateConsoleName("New Name", for: console.id)

        let all = try store.fetchConsoles(for: track.id)
        XCTAssertEqual(all.first?.name, "New Name")
        // worktreeName must NOT be changed
        XCTAssertEqual(all.first?.worktreeName, "old-name")
    }

    func testSuspendAllLiveConsoles() throws {
        let track = WorkTrack(name: "T")
        try store.insertTrack(track)

        let c1 = Console(trackId: track.id, name: "C1", worktreeName: "c1")
        let c2 = Console(trackId: track.id, name: "C2", worktreeName: "c2")
        try store.insertConsole(c1)
        try store.insertConsole(c2)

        try store.suspendAllLiveConsoles()

        let all = try store.fetchAllConsoles()
        XCTAssertTrue(all.allSatisfy { $0.runtimeStatus == .suspended })
    }

    // MARK: - ActivityLog

    func testInsertAndFetchActivityLog() throws {
        let track = WorkTrack(name: "T")
        try store.insertTrack(track)
        let console = Console(trackId: track.id, name: "C", worktreeName: "c")
        try store.insertConsole(console)

        let entry = ActivityLogEntry(terminalId: console.id, message: "Hello world")
        try store.insertActivityLog(entry)

        let log = try store.fetchActivityLog(for: console.id)
        XCTAssertEqual(log.count, 1)
        XCTAssertEqual(log.first?.message, "Hello world")
    }

    func testDeleteConsoleCascadesActivityLog() throws {
        let track = WorkTrack(name: "T")
        try store.insertTrack(track)
        let console = Console(trackId: track.id, name: "C", worktreeName: "c")
        try store.insertConsole(console)

        let entry = ActivityLogEntry(terminalId: console.id, message: "Some log")
        try store.insertActivityLog(entry)

        try store.deleteConsole(id: console.id)
        let log = try store.fetchActivityLog(for: console.id)
        XCTAssertTrue(log.isEmpty)
    }
}
