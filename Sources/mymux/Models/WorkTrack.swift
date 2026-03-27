import Foundation
import GRDB

struct WorkTrack: Identifiable, Codable, FetchableRecord, PersistableRecord {
    var id: UUID
    var name: String
    var repoPath: String?
    var branch: String?
    var contextNotes: String
    var status: TrackStatus
    var createdAt: Date
    var updatedAt: Date

    enum TrackStatus: String, Codable {
        case active
        case archived
    }

    init(
        id: UUID = UUID(),
        name: String,
        repoPath: String? = nil,
        branch: String? = nil,
        contextNotes: String = "",
        status: TrackStatus = .active
    ) {
        self.id = id
        self.name = name
        self.repoPath = repoPath
        self.branch = branch
        self.contextNotes = contextNotes
        self.status = status
        let now = Date()
        self.createdAt = now
        self.updatedAt = now
    }

    static let databaseTableName = "work_tracks"

    enum Columns: String, ColumnExpression {
        case id, name, repoPath, branch, contextNotes, status, createdAt, updatedAt
    }

    static let consoles = hasMany(Console.self, using: Console.ForeignKeys.trackId)
}
