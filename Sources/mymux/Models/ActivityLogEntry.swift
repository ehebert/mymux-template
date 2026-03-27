import Foundation
import GRDB

struct ActivityLogEntry: Identifiable, Codable, FetchableRecord, PersistableRecord {
    var id: UUID
    var terminalId: UUID
    var message: String
    var createdAt: Date

    init(id: UUID = UUID(), terminalId: UUID, message: String) {
        self.id = id
        self.terminalId = terminalId
        self.message = message
        self.createdAt = Date()
    }

    static let databaseTableName = "activity_log"

    enum Columns: String, ColumnExpression {
        case id, terminalId, message, createdAt
    }

    enum ForeignKeys {
        static let terminalId = ForeignKey(["terminalId"])
    }

    static let console = belongsTo(Console.self, using: ForeignKeys.terminalId)
}
