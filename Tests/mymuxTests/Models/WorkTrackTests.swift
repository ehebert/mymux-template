import XCTest
import GRDB
@testable import mymux

final class WorkTrackTests: XCTestCase {
    var db: DatabaseQueue!

    override func setUpWithError() throws {
        db = try DatabaseQueue()
        try db.write { d in
            try d.create(table: "work_tracks") { t in
                t.primaryKey("id", .text).notNull()
                t.column("name", .text).notNull()
                t.column("repoPath", .text)
                t.column("branch", .text)
                t.column("contextNotes", .text).notNull().defaults(to: "")
                t.column("status", .text).notNull().defaults(to: "active")
                t.column("createdAt", .datetime).notNull()
                t.column("updatedAt", .datetime).notNull()
            }
        }
    }

    func testInsertAndFetch() throws {
        let track = WorkTrack(name: "Test Track", repoPath: "/tmp/repo")
        try db.write { d in try track.insert(d) }

        let fetched = try db.read { d in try WorkTrack.fetchOne(d, key: track.id.uuidString) }
        XCTAssertNotNil(fetched)
        XCTAssertEqual(fetched?.name, "Test Track")
        XCTAssertEqual(fetched?.repoPath, "/tmp/repo")
        XCTAssertEqual(fetched?.status, .active)
    }

    func testDefaultContextNotes() throws {
        let track = WorkTrack(name: "Minimal")
        try db.write { d in try track.insert(d) }
        let fetched = try db.read { d in try WorkTrack.fetchOne(d, key: track.id.uuidString) }
        XCTAssertEqual(fetched?.contextNotes, "")
    }

    func testStatusRoundTrip() throws {
        var track = WorkTrack(name: "Archived")
        track.status = .archived
        try db.write { d in try track.insert(d) }
        let fetched = try db.read { d in try WorkTrack.fetchOne(d, key: track.id.uuidString) }
        XCTAssertEqual(fetched?.status, .archived)
    }
}
