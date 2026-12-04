import Foundation
import SwiftData
import Testing
@testable import Bible

@MainActor
struct AppBackupTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    /// Held for the test's lifetime: a context doesn't keep its container alive.
    private var containers: [ModelContainer] = []

    private mutating func makeContext() throws -> ModelContext {
        let schema = Schema([
            VerseNote.self, UserNote.self, Favorite.self, Bookmark.self,
            SavedCrossReference.self, PrayerList.self, PrayerTopic.self
        ])
        let configuration = ModelConfiguration(
            "AppBackupTests-\(UUID().uuidString)",
            schema: schema,
            isStoredInMemoryOnly: true,
            // The test host has the iCloud entitlement; keep the account's data out.
            cloudKitDatabase: .none
        )
        let container = try ModelContainer(for: schema, configurations: [configuration])
        containers.append(container)
        return container.mainContext
    }

    private static let plan = ReadingPlan(
        id: "sample",
        title: "Sample",
        description: "A sample plan.",
        category: "Testing",
        difficulty: "beginner",
        planType: "guided",
        durationDays: 2,
        days: [
            PlanDay(day: 1, title: "One", readings: [PlanReading(book: "Test", chapter: 1)]),
            PlanDay(day: 2, title: "Two", readings: [PlanReading(book: "Test", chapter: 2)])
        ]
    )

    private func makePlanStore() -> ReadingPlanStore {
        let defaults = UserDefaults(suiteName: "AppBackupTests-\(UUID().uuidString)")!
        return ReadingPlanStore(defaults: defaults, catalog: [Self.plan], publishesChanges: false)
    }

    /// One of everything a backup holds.
    private func fill(_ context: ModelContext, plans: ReadingPlanStore) throws {
        let written = VerseNote(bookName: "John", chapterNumber: 3, verseNumber: 16, verseText: "For God so loved", content: "Love")
        written.title = "God's love"
        context.insert(written)
        context.insert(VerseNote(bookName: "Psalms", chapterNumber: 23, verseNumber: 1, verseText: "The Lord", highlightColor: "yellow"))

        let sermon = UserNote()
        sermon.title = "Sunday"
        sermon.content = "Grace"
        sermon.sermonSpeaker = "Pastor"
        sermon.createdAt = now
        context.insert(sermon)

        context.insert(Favorite(bookName: "Romans", chapterNumber: 8, verseNumber: 28, verseText: "All things"))
        let bookmark = Bookmark()
        bookmark.bookName = "Genesis"
        bookmark.chapterNumber = 1
        bookmark.verseNumber = 1
        context.insert(bookmark)
        context.insert(SavedCrossReference(entryID: 42, savedAt: now))

        let list = PrayerList(name: "Family")
        context.insert(list)
        let topic = PrayerTopic(title: "Mom's health", list: list)
        topic.prayedCount = 7
        topic.verseReferences = ["Philippians 4:6-7"]
        context.insert(topic)
        context.insert(PrayerTopic(title: "Unlisted"))
        try context.save()

        #expect(plans.start("sample", now: now))
    }

    @Test mutating func backingUpAndRestoringIntoAnEmptyLibraryBringsEverythingBack() throws {
        let source = try makeContext()
        let sourcePlans = makePlanStore()
        try fill(source, plans: sourcePlans)
        let backup = try AppBackupMaker.make(in: source, plans: sourcePlans, now: now)

        // Through the file format, as a person would.
        let reread = try AppBackup.decode(backup.encoded())
        #expect(reread == backup)

        let target = try makeContext()
        let targetPlans = makePlanStore()
        let result = try AppBackupRestorer.restore(reread, in: target, plans: targetPlans)

        #expect(result.added == AppBackup.Counts(
            notes: 2, highlights: 1, favorites: 1, bookmarks: 1,
            crossReferences: 1, prayerLists: 1, prayerTopics: 2, readingPlans: 1
        ))
        #expect(result.alreadyHere == 0)

        let note = try #require(try target.fetch(FetchDescriptor<VerseNote>()).first { $0.bookName == "John" })
        #expect(note.title == "God's love")
        #expect(note.content == "Love")
        #expect(try target.fetch(FetchDescriptor<UserNote>()).first?.sermonSpeaker == "Pastor")
        #expect(try target.fetch(FetchDescriptor<Bookmark>()).first?.bookName == "Genesis")
        #expect(try target.fetch(FetchDescriptor<SavedCrossReference>()).first?.entryID == 42)

        let list = try #require(try target.fetch(FetchDescriptor<PrayerList>()).first)
        let sourceList = try #require(try source.fetch(FetchDescriptor<PrayerList>()).first)
        #expect(list.identifier == sourceList.identifier)
        let topic = try #require(list.topics?.first)
        #expect(topic.title == "Mom's health")
        #expect(topic.prayedCount == 7)
        #expect(topic.verseReferences == ["Philippians 4:6-7"])
        #expect(targetPlans.enrollment(for: "sample")?.startedAt == now)
    }

    @Test mutating func restoringTheSameBackupTwiceAddsNothingTheSecondTime() throws {
        let context = try makeContext()
        let plans = makePlanStore()
        try fill(context, plans: plans)
        let backup = try AppBackupMaker.make(in: context, plans: plans, now: now)

        let target = try makeContext()
        let targetPlans = makePlanStore()
        _ = try AppBackupRestorer.restore(backup, in: target, plans: targetPlans)
        let second = try AppBackupRestorer.restore(backup, in: target, plans: targetPlans)

        #expect(second.added.total == 0)
        #expect(second.alreadyHere > 0)
        #expect(try target.fetchCount(FetchDescriptor<VerseNote>()) == 2)
        #expect(try target.fetchCount(FetchDescriptor<UserNote>()) == 1)
        #expect(try target.fetchCount(FetchDescriptor<PrayerTopic>()) == 2)
    }

    @Test mutating func restoringNeverOverwritesWhatIsAlreadyHere() throws {
        let source = try makeContext()
        let old = VerseNote(bookName: "John", chapterNumber: 3, verseNumber: 16, verseText: "", content: "Old thoughts", highlightColor: "yellow")
        source.insert(old)
        source.insert(VerseNote(bookName: "John", chapterNumber: 3, verseNumber: 17, verseText: "", content: "To fill in"))
        try source.save()
        let backup = try AppBackupMaker.make(in: source, plans: makePlanStore(), now: now)

        let target = try makeContext()
        // Written since the backup, with its own color.
        target.insert(VerseNote(bookName: "John", chapterNumber: 3, verseNumber: 16, verseText: "", content: "New thoughts", highlightColor: "blue"))
        // A highlight with no writing yet.
        target.insert(VerseNote(bookName: "John", chapterNumber: 3, verseNumber: 17, verseText: "", highlightColor: "green"))
        try target.save()

        let result = try AppBackupRestorer.restore(backup, in: target, plans: makePlanStore())

        let notes = try target.fetch(FetchDescriptor<VerseNote>())
        let verse16 = notes.filter { $0.verseNumber == 16 }
        // Both writings kept; the color here is unchanged.
        #expect(Set(verse16.map(\.content)) == ["Old thoughts", "New thoughts"])
        #expect(verse16.first { $0.content == "New thoughts" }?.highlightColor == "blue")
        #expect(verse16.first { $0.content == "Old thoughts" }?.highlightColor == "")
        // Writing fills the highlight-only note; its color stays.
        let verse17 = notes.filter { $0.verseNumber == 17 }
        #expect(verse17.count == 1)
        #expect(verse17.first?.content == "To fill in")
        #expect(verse17.first?.highlightColor == "green")
        #expect(result.added.notes == 2)
        #expect(result.added.highlights == 0)
    }

    @Test mutating func aPlanStoppedByDeleteAllComesBackAndWinsOverTheStoppedCopy() throws {
        let plans = makePlanStore()
        #expect(plans.start("sample", now: now))
        let backup = try AppBackupMaker.make(in: try makeContext(), plans: plans, now: now)

        let later = now.addingTimeInterval(3600)
        plans.clearAll(now: later)
        #expect(plans.enrollment(for: "sample") == nil)

        let restoredAt = later.addingTimeInterval(60)
        let result = plans.restore(backup.readingPlans, now: restoredAt)
        #expect(result.restored == 1)
        let enrollment = try #require(plans.enrollment(for: "sample"))
        #expect(enrollment.startedAt == now)
        #expect(enrollment.updatedAt == restoredAt)

        // Another device still holding the stopped copy merges to the restored one.
        var stopped = enrollment
        stopped.isStopped = true
        stopped.updatedAt = later
        let merged = PlanEnrollment.merged(enrollment, stopped)
        #expect(!merged.isStopped)
    }

    @Test func restoringPlansRespectsTheActivePlanLimit() {
        let catalog = (1...4).map { index in
            ReadingPlan(
                id: "plan\(index)", title: "Plan \(index)", description: "", category: "Testing",
                difficulty: "beginner", planType: "guided", durationDays: 1,
                days: [PlanDay(day: 1, title: "One", readings: [PlanReading(book: "Test", chapter: 1)])]
            )
        }
        let defaults = UserDefaults(suiteName: "AppBackupTests-\(UUID().uuidString)")!
        let plans = ReadingPlanStore(defaults: defaults, catalog: catalog, publishesChanges: false)
        var backup = ReadingPlansDocument()
        for plan in catalog {
            backup.enrollments[plan.id] = PlanEnrollment(planID: plan.id, startedAt: now)
        }

        let result = plans.restore(backup, now: now)
        #expect(result.restored == ReadingPlanStore.maximumActivePlans)
        #expect(result.overLimit == 4 - ReadingPlanStore.maximumActivePlans)
        #expect(plans.activePlans.count == ReadingPlanStore.maximumActivePlans)
    }

    @Test func aFileFromANewerVersionOrAnotherAppIsRefused() throws {
        var newer = AppBackup(createdAt: now)
        newer.formatVersion = AppBackup.currentFormatVersion + 1
        #expect(throws: AppBackup.ReadError.newerVersion) { try AppBackup.decode(newer.encoded()) }
        #expect(throws: AppBackup.ReadError.unreadable) { try AppBackup.decode(Data("{\"name\":\"x\"}".utf8)) }
        #expect(throws: AppBackup.ReadError.unreadable) { try AppBackup.decode(Data("not json".utf8)) }
    }

    @Test func theSummaryNamesOnlyWhatTheBackupHolds() {
        let counts = AppBackup.Counts(notes: 2, highlights: 0, favorites: 1, prayerLists: 1)
        #expect(counts.summary == "2 notes, 1 favorite, and 1 prayer list")
    }
}
