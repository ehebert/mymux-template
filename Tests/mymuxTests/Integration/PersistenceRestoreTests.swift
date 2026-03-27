import XCTest
@testable import mymux

final class PersistenceRestoreTests: XCTestCase {
    func testQuitHandlerSuspendsAllLiveSessions() throws {
        let store = try SQLiteStore(path: ":memory:")

        let track = WorkTrack(name: "Track A")
        try store.insertTrack(track)

        let c1 = Console(trackId: track.id, name: "C1", worktreeName: "c1")
        let c2 = Console(trackId: track.id, name: "C2", worktreeName: "c2")
        try store.insertConsole(c1)
        try store.insertConsole(c2)

        // Simulate app quit: suspend all live consoles
        try store.suspendAllLiveConsoles()

        let restored = try store.fetchAllConsoles()
        XCTAssertTrue(restored.allSatisfy { $0.runtimeStatus == .suspended })
    }

    func testRestoreShowsAllTracksAndConsoles() throws {
        let store = try SQLiteStore(path: ":memory:")

        let track1 = WorkTrack(name: "Track 1")
        let track2 = WorkTrack(name: "Track 2")
        try store.insertTrack(track1)
        try store.insertTrack(track2)

        try store.insertConsole(Console(trackId: track1.id, name: "C1", worktreeName: "c1"))
        try store.insertConsole(Console(trackId: track2.id, name: "C2", worktreeName: "c2"))

        // Simulate app relaunch: fetch all active tracks
        let tracks = try store.fetchAllActiveTracks()
        XCTAssertEqual(tracks.count, 2)

        let allConsoles = try store.fetchAllConsoles()
        XCTAssertEqual(allConsoles.count, 2)
    }

    func testWorktreeNameStableAfterNameUpdate() throws {
        let store = try SQLiteStore(path: ":memory:")
        let track = WorkTrack(name: "T")
        try store.insertTrack(track)

        let console = Console(trackId: track.id, name: "Auth Refactor", worktreeName: "auth-refactor")
        try store.insertConsole(console)

        // Simulate set_terminal_title — updates name, NOT worktreeName
        try store.updateConsoleName("Auth Refactor — Phase 2", for: console.id)

        let updated = try store.fetchConsoles(for: track.id)
        XCTAssertEqual(updated.first?.name, "Auth Refactor — Phase 2")
        XCTAssertEqual(updated.first?.worktreeName, "auth-refactor")  // MUST be unchanged
    }
}
