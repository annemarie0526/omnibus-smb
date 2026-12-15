import Foundation
import SwiftData

/// Creates the app's single SwiftData store. All shows share one database; isolation comes from
/// every record belonging to one show (decision: Docs/Decisions.md).
enum ShowStore {
    static let schema = Schema([Show.self, Script.self, Cue.self, FrenchScene.self,
                                ShowScene.self, Prop.self, RunSheetEntry.self,
                                Contact.self, MedicalNote.self, DistributionList.self, Recipient.self,
                                Report.self, DepartmentNote.self,
                                ShowCharacter.self, DailyCall.self, CallBlock.self, CallEntry.self,
                                BlockingDot.self, LineNote.self])

    /// Local-only until M3, which switches `cloudKitDatabase` to `.automatic`.
    static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: config)
    }
}

/// Soft delete for shows. A trashed show is kept for `retentionDays`, then permanently deleted
/// with everything it owns. The user can also empty the trash early.
enum Trash {
    static let retentionDays = 90

    static func move(_ show: Show, now: Date = .now) { show.deletedAt = now }
    static func restore(_ show: Show) { show.deletedAt = nil }

    /// The date a trashed show will be permanently deleted.
    static func purgeDate(for show: Show) -> Date? {
        show.deletedAt.flatMap { Calendar.current.date(byAdding: .day, value: retentionDays, to: $0) }
    }

    /// Permanently deletes shows whose retention period has ended. Runs at launch.
    static func purgeExpired(in context: ModelContext, now: Date = .now) throws {
        for show in try trashed(in: context) where purgeDate(for: show).map({ $0 <= now }) == true {
            context.delete(show)
        }
        try context.save()
    }

    /// Permanently deletes every trashed show now.
    static func empty(in context: ModelContext) throws {
        for show in try trashed(in: context) { context.delete(show) }
        try context.save()
    }

    private static func trashed(in context: ModelContext) throws -> [Show] {
        try context.fetch(FetchDescriptor<Show>(predicate: #Predicate { $0.deletedAt != nil }))
    }
}
