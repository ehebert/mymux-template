import Foundation
import GRDB

// MARK: - Persisted runtime status

enum RuntimeStatus: String, Codable, CaseIterable {
    case live
    case suspended
    case completed
}

// MARK: - Runtime-only display status (not persisted)

enum DisplayStatus {
    case active      // PTY produced output within ~1 second
    case thinking    // Silent >~1s; no prompt pattern detected
    case waiting     // Silent + prompt pattern detected
    case suspended   // Process exited or app-quit mark
    case completed   // Session ended successfully
}

// MARK: - Console record

struct Console: Identifiable, Codable, FetchableRecord, PersistableRecord {
    var id: UUID
    var trackId: UUID
    var name: String
    /// Kebab-case derivative of original name. IMMUTABLE after creation.
    var worktreeName: String
    var runtimeStatus: RuntimeStatus
    var createdAt: Date
    var lastAccessedAt: Date?

    init(
        id: UUID = UUID(),
        trackId: UUID,
        name: String,
        worktreeName: String,
        runtimeStatus: RuntimeStatus = .live
    ) {
        self.id = id
        self.trackId = trackId
        self.name = name
        self.worktreeName = worktreeName
        self.runtimeStatus = runtimeStatus
        self.createdAt = Date()
        self.lastAccessedAt = nil
    }

    static let databaseTableName = "terminals"

    enum Columns: String, ColumnExpression {
        case id, trackId, name, worktreeName, runtimeStatus, createdAt, lastAccessedAt
    }

    enum ForeignKeys {
        static let trackId = ForeignKey(["trackId"])
    }

    static let track = belongsTo(WorkTrack.self, using: ForeignKeys.trackId)
    static let activityLog = hasMany(ActivityLogEntry.self, using: ActivityLogEntry.ForeignKeys.terminalId)
}
