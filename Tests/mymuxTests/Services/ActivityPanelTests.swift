import XCTest
import GRDB
@testable import mymux

final class ActivityPanelTests: XCTestCase {
    var store: SQLiteStore!

    override func setUpWithError() throws {
        store = try SQLiteStore(path: ":memory:")
    }

    func testValueObservationFiresOnInsert() throws {
        let track = WorkTrack(name: "T")
        try store.insertTrack(track)
        let console = Console(trackId: track.id, name: "C", worktreeName: "c")
        try store.insertConsole(console)

        var received: [[ActivityLogEntry]] = []
        let expectation = self.expectation(description: "observation fires")

        let cancellable = store.observeActivityLog(for: console.id).start(
            in: store.pool,
            scheduling: .async(onQueue: .main),
            onError: { XCTFail("Observation error: \($0)") },
            onChange: { entries in
                received.append(entries)
                if !entries.isEmpty { expectation.fulfill() }
            }
        )

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            let entry = ActivityLogEntry(terminalId: console.id, message: "Hello from Claude")
            try? self.store.insertActivityLog(entry)
        }

        waitForExpectations(timeout: 2.0)
        XCTAssertFalse(received.filter { !$0.isEmpty }.isEmpty)
        XCTAssertEqual(received.last?.first?.message, "Hello from Claude")
        cancellable.cancel()
    }

    func testEntriesFilteredByTerminalId() throws {
        let track = WorkTrack(name: "T")
        try store.insertTrack(track)
        let c1 = Console(trackId: track.id, name: "C1", worktreeName: "c1")
        let c2 = Console(trackId: track.id, name: "C2", worktreeName: "c2")
        try store.insertConsole(c1)
        try store.insertConsole(c2)

        try store.insertActivityLog(ActivityLogEntry(terminalId: c1.id, message: "For C1"))
        try store.insertActivityLog(ActivityLogEntry(terminalId: c2.id, message: "For C2"))

        let log1 = try store.fetchActivityLog(for: c1.id)
        let log2 = try store.fetchActivityLog(for: c2.id)

        XCTAssertEqual(log1.count, 1)
        XCTAssertEqual(log1.first?.message, "For C1")
        XCTAssertEqual(log2.count, 1)
        XCTAssertEqual(log2.first?.message, "For C2")
    }

    func testEntriesOrderedByCreatedAt() throws {
        let track = WorkTrack(name: "T")
        try store.insertTrack(track)
        let console = Console(trackId: track.id, name: "C", worktreeName: "c")
        try store.insertConsole(console)

        for i in 1...5 {
            try store.insertActivityLog(ActivityLogEntry(terminalId: console.id, message: "Entry \(i)"))
            Thread.sleep(forTimeInterval: 0.01)
        }

        let log = try store.fetchActivityLog(for: console.id)
        XCTAssertEqual(log.count, 5)
        for i in 0..<4 {
            XCTAssertLessThanOrEqual(log[i].createdAt, log[i + 1].createdAt)
        }
    }
}
