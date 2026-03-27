import Foundation
import GRDB

final class SQLiteStore {
    let pool: DatabasePool

    init(path: String = SQLiteStore.defaultPath) throws {
        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        pool = try DatabasePool(path: path)
        try migrate()
    }

    static var defaultPath: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return "\(home)/.mymux/mymux.db"
    }

    // MARK: - Migrations

    private func migrate() throws {
        var migrator = DatabaseMigrator()

        migrator.registerMigration("v1_initial") { db in
            try db.create(table: "work_tracks") { t in
                t.primaryKey("id", .text).notNull()
                t.column("name", .text).notNull()
                t.column("repoPath", .text)
                t.column("branch", .text)
                t.column("contextNotes", .text).notNull().defaults(to: "")
                t.column("status", .text).notNull().defaults(to: "active")
                    .check(sql: "status IN ('active','archived')")
                t.column("createdAt", .datetime).notNull()
                t.column("updatedAt", .datetime).notNull()
            }

            try db.create(table: "terminals") { t in
                t.primaryKey("id", .text).notNull()
                t.column("trackId", .text).notNull()
                    .references("work_tracks", onDelete: .cascade)
                t.column("name", .text).notNull()
                t.column("worktreeName", .text).notNull()
                t.column("runtimeStatus", .text).notNull().defaults(to: "live")
                    .check(sql: "runtimeStatus IN ('live','suspended','completed')")
                t.column("createdAt", .datetime).notNull()
                t.column("lastAccessedAt", .datetime)
            }

            try db.create(table: "activity_log") { t in
                t.primaryKey("id", .text).notNull()
                t.column("terminalId", .text).notNull()
                    .references("terminals", onDelete: .cascade)
                t.column("message", .text).notNull()
                t.column("createdAt", .datetime).notNull()
            }

            try db.create(index: "idx_terminals_trackId", on: "terminals", columns: ["trackId"])
            try db.create(index: "idx_activity_terminalId", on: "activity_log", columns: ["terminalId"])
            try db.create(
                index: "idx_activity_terminalId_createdAt",
                on: "activity_log",
                columns: ["terminalId", "createdAt"]
            )
        }

        try migrator.migrate(pool)
    }

    // MARK: - WorkTrack CRUD

    func insertTrack(_ track: WorkTrack) throws {
        do {
            try pool.write { db in try track.insert(db) }
            log("[DB_WRITE] op=insert table=work_tracks id=\(track.id)")
        } catch {
            log("[DB_ERROR] op=insert table=work_tracks error=\(error)")
            throw error
        }
    }

    func fetchAllActiveTracks() throws -> [WorkTrack] {
        try pool.read { db in
            try WorkTrack.filter(WorkTrack.Columns.status == "active")
                .order(WorkTrack.Columns.createdAt)
                .fetchAll(db)
        }
    }

    func deleteTrack(id: UUID) throws {
        do {
            try pool.write { db in
                try WorkTrack.deleteOne(db, key: id.uuidString)
            }
            log("[DB_WRITE] op=delete table=work_tracks id=\(id)")
        } catch {
            log("[DB_ERROR] op=delete table=work_tracks id=\(id) error=\(error)")
            throw error
        }
    }

    func updateTrack(_ track: WorkTrack) throws {
        var updated = track
        updated.updatedAt = Date()
        do {
            try pool.write { db in try updated.update(db) }
            log("[DB_WRITE] op=update table=work_tracks id=\(track.id)")
        } catch {
            log("[DB_ERROR] op=update table=work_tracks id=\(track.id) error=\(error)")
            throw error
        }
    }

    // MARK: - Console CRUD

    func insertConsole(_ console: Console) throws {
        do {
            try pool.write { db in try console.insert(db) }
            log("[DB_WRITE] op=insert table=terminals id=\(console.id)")
        } catch {
            log("[DB_ERROR] op=insert table=terminals error=\(error)")
            throw error
        }
    }

    func fetchConsoles(for trackId: UUID) throws -> [Console] {
        try pool.read { db in
            try Console.filter(Console.Columns.trackId == trackId.uuidString)
                .order(Console.Columns.createdAt)
                .fetchAll(db)
        }
    }

    func fetchAllConsoles() throws -> [Console] {
        try pool.read { db in
            try Console.order(Console.Columns.createdAt).fetchAll(db)
        }
    }

    func deleteConsole(id: UUID) throws {
        do {
            try pool.write { db in
                try Console.deleteOne(db, key: id.uuidString)
            }
            log("[DB_WRITE] op=delete table=terminals id=\(id)")
        } catch {
            log("[DB_ERROR] op=delete table=terminals id=\(id) error=\(error)")
            throw error
        }
    }

    func updateConsoleName(_ name: String, for id: UUID) throws {
        do {
            try pool.write { db in
                try db.execute(
                    sql: "UPDATE terminals SET name = ? WHERE id = ?",
                    arguments: [name, id.uuidString]
                )
            }
            log("[DB_WRITE] op=update table=terminals id=\(id) field=name")
        } catch {
            log("[DB_ERROR] op=update table=terminals id=\(id) error=\(error)")
            throw error
        }
    }

    func updateConsoleRuntimeStatus(_ status: RuntimeStatus, for id: UUID) throws {
        do {
            try pool.write { db in
                try db.execute(
                    sql: "UPDATE terminals SET runtimeStatus = ? WHERE id = ?",
                    arguments: [status.rawValue, id.uuidString]
                )
            }
            log("[DB_WRITE] op=update table=terminals id=\(id) field=runtimeStatus value=\(status.rawValue)")
        } catch {
            log("[DB_ERROR] op=update table=terminals id=\(id) error=\(error)")
            throw error
        }
    }

    func updateConsoleTrack(_ trackId: UUID, for consoleId: UUID) throws {
        do {
            try pool.write { db in
                try db.execute(
                    sql: "UPDATE terminals SET trackId = ? WHERE id = ?",
                    arguments: [trackId.uuidString, consoleId.uuidString]
                )
            }
            log("[DB_WRITE] op=update table=terminals id=\(consoleId) field=trackId")
        } catch {
            log("[DB_ERROR] op=update table=terminals id=\(consoleId) error=\(error)")
            throw error
        }
    }

    func suspendAllLiveConsoles() throws {
        do {
            try pool.write { db in
                try db.execute(
                    sql: "UPDATE terminals SET runtimeStatus = 'suspended' WHERE runtimeStatus = 'live'"
                )
            }
            log("[DB_WRITE] op=update table=terminals field=runtimeStatus value=suspended scope=all_live")
        } catch {
            log("[DB_ERROR] op=suspendAll table=terminals error=\(error)")
            throw error
        }
    }

    // MARK: - ActivityLogEntry CRUD

    func insertActivityLog(_ entry: ActivityLogEntry) throws {
        do {
            try pool.write { db in try entry.insert(db) }
            log("[DB_WRITE] op=insert table=activity_log id=\(entry.id)")
        } catch {
            log("[DB_ERROR] op=insert table=activity_log error=\(error)")
            throw error
        }
    }

    func fetchActivityLog(for terminalId: UUID) throws -> [ActivityLogEntry] {
        try pool.read { db in
            try ActivityLogEntry
                .filter(ActivityLogEntry.Columns.terminalId == terminalId.uuidString)
                .order(ActivityLogEntry.Columns.createdAt)
                .fetchAll(db)
        }
    }

    // MARK: - ValueObservation helpers

    func observeActivityLog(for terminalId: UUID) -> ValueObservation<ValueReducers.Fetch<[ActivityLogEntry]>> {
        ValueObservation.tracking { db in
            try ActivityLogEntry
                .filter(ActivityLogEntry.Columns.terminalId == terminalId.uuidString)
                .order(ActivityLogEntry.Columns.createdAt)
                .fetchAll(db)
        }
    }

    func observeTracks() -> ValueObservation<ValueReducers.Fetch<[WorkTrack]>> {
        ValueObservation.tracking { db in
            try WorkTrack.filter(WorkTrack.Columns.status == "active")
                .order(WorkTrack.Columns.createdAt)
                .fetchAll(db)
        }
    }

    // MARK: - Private

    private func log(_ message: String) {
        print(message)
    }
}
