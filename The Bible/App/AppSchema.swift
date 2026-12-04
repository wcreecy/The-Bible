import SwiftData

/// Every SwiftData model in the app's store, listed once so the CloudKit, local, and in-memory
/// containers always open the same schema.
///
/// Adding a model? Also decide whether `AppBackup` should export it and `AppDataEraser` should
/// delete it; both handle each model explicitly. `ReadingProgress` is the one model left out of
/// backups on purpose: it is a legacy record kept only so existing stores open unchanged.
nonisolated enum AppSchema {
    static let models: [any PersistentModel.Type] = [
        ReadingProgress.self,
        Favorite.self,
        Bookmark.self,
        SavedCrossReference.self,
        VerseNote.self,
        UserNote.self,
        PrayerList.self,
        PrayerTopic.self,
    ]

    static var schema: Schema { Schema(models) }
}
