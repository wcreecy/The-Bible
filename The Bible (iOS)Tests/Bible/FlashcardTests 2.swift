import Foundation
import SwiftData
import Testing
@testable import Bible

@MainActor
struct FlashcardSchedulerTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    /// 2026-12-06 18:30 UTC.
    private let now = Date(timeIntervalSince1970: 1_796_581_800)

    private func days(after date: Date, _ count: Int) -> Date {
        calendar.date(byAdding: .day, value: count, to: calendar.startOfDay(for: date))!
    }

    @Test
    func aNewVerseKnownFirstTimeMovesUpAndComesBackInThreeDays() {
        let next = FlashcardScheduler.next(after: .new, grade: .gotIt, now: now, calendar: calendar)
        #expect(next.level == 1)
        #expect(next.dueAt == days(after: now, 3))
        #expect(next.practicedAt == now)
    }

    @Test
    func aMissStartsOverAndComesBackTomorrow() {
        let known = FlashcardMemory(level: 4, dueAt: now, practicedAt: now)
        let next = FlashcardScheduler.next(after: known, grade: .again, now: now, calendar: calendar)
        #expect(next.level == 0)
        #expect(next.dueAt == days(after: now, 1))
    }

    @Test
    func helpKeepsTheLevelButComesBackTomorrow() {
        let known = FlashcardMemory(level: 3, dueAt: now, practicedAt: now)
        let next = FlashcardScheduler.next(after: known, grade: .gotItWithHelp, now: now, calendar: calendar)
        #expect(next.level == 3)
        #expect(next.dueAt == days(after: now, 1))
    }

    @Test
    func theLevelStopsAtTheTop() {
        let top = FlashcardMemory(level: FlashcardScheduler.maxLevel, dueAt: now, practicedAt: now)
        let next = FlashcardScheduler.next(after: top, grade: .gotIt, now: now, calendar: calendar)
        #expect(next.level == FlashcardScheduler.maxLevel)
        #expect(next.dueAt == days(after: now, FlashcardScheduler.intervals.last!))
    }

    @Test
    func extraPracticeBeforeADueDateKeepsTheSchedule() {
        let notDue = FlashcardMemory(level: 4, dueAt: now.addingTimeInterval(86_400 * 10), practicedAt: now.addingTimeInterval(-86_400))
        let known = FlashcardScheduler.next(after: notDue, grade: .gotIt, now: now, calendar: calendar)
        #expect(known.level == 4)
        #expect(known.dueAt == notDue.dueAt)
        #expect(known.practicedAt == now)

        // Missing it still shows it needs review.
        let missed = FlashcardScheduler.next(after: notDue, grade: .again, now: now, calendar: calendar)
        #expect(missed.level == 0)
        #expect(missed.dueAt == days(after: now, 1))
    }

    @Test
    func newVersesAreNeverDueAndPracticedOnesAreDueOnTheirDay() {
        #expect(!FlashcardScheduler.isDue(.new, now: now))
        #expect(FlashcardScheduler.isDue(FlashcardMemory(level: 1, dueAt: now, practicedAt: now), now: now))
        #expect(!FlashcardScheduler.isDue(FlashcardMemory(level: 1, dueAt: now.addingTimeInterval(60), practicedAt: now), now: now))
    }

    @Test
    func stagesFollowTheLevel() {
        #expect(FlashcardScheduler.stage(of: .new) == .new)
        #expect(FlashcardScheduler.stage(of: FlashcardMemory(level: 0, dueAt: now, practicedAt: now)) == .learning)
        #expect(FlashcardScheduler.stage(of: FlashcardMemory(level: 2, dueAt: now, practicedAt: now)) == .familiar)
        #expect(FlashcardScheduler.stage(of: FlashcardMemory(level: FlashcardScheduler.memorizedLevel, dueAt: now, practicedAt: now)) == .memorized)
    }
}

@MainActor
struct FlashcardTextTests {
    private let verse = "For God so loved the world, that he gave his only begotten Son, that whosoever believeth in him should not perish, but have everlasting life."

    @Test
    func blanksAreStableAndScaleWithTheAmount() {
        let words = FlashcardText.words(verse)
        let fewer = FlashcardText.hiddenWordIndices(in: words, amount: .fewer)
        let some = FlashcardText.hiddenWordIndices(in: words, amount: .some)
        let most = FlashcardText.hiddenWordIndices(in: words, amount: .most)

        #expect(some == FlashcardText.hiddenWordIndices(in: words, amount: .some))
        #expect(!fewer.isEmpty)
        #expect(most.count > some.count)
    }

    @Test
    func eachSessionHidesDifferentWordsButASessionKeepsItsOwn() {
        let words = FlashcardText.words(verse)
        let first = FlashcardText.hiddenWordIndices(in: words, amount: .some, seed: 41)
        #expect(first == FlashcardText.hiddenWordIndices(in: words, amount: .some, seed: 41))

        let sessions = Set((1...20).map { FlashcardText.hiddenWordIndices(in: words, amount: .some, seed: $0) })
        #expect(sessions.count > 5)
    }

    @Test
    func aVerseOfShortWordsStillHidesOne() {
        let words = FlashcardText.words("I am he.")
        #expect(FlashcardText.hiddenWordIndices(in: words, amount: .fewer).count == 1)
    }

    @Test
    func firstLettersKeepPunctuation() {
        #expect(FlashcardText.firstLetter(of: "shepherd;") == "s;")
        #expect(FlashcardText.firstLetter(of: "“Behold,") == "“B,")
        #expect(FlashcardText.firstLetter(of: "—") == "—")
    }

    @Test
    func anExactVerseIsCorrectWhateverItsCaseAndPunctuation() {
        let check = FlashcardText.check(typed: verse.lowercased().replacingOccurrences(of: ",", with: ""), against: verse)
        #expect(check.score == 1)
        #expect(check.isCorrect)
        #expect(check.missedWordIndices.isEmpty)
    }

    @Test
    func missedWordsAreMarked() {
        let check = FlashcardText.check(typed: "The LORD is shepherd I shall not want", against: "The LORD is my shepherd; I shall not want.")
        #expect(check.missedWordIndices == [3])
        #expect(check.score < 1)
    }

    @Test
    func extraWordsCountAgainstTheScore() {
        let exact = FlashcardText.check(typed: "Jesus wept", against: "Jesus wept.")
        let padded = FlashcardText.check(typed: "Jesus wept and wept and wept", against: "Jesus wept.")
        #expect(padded.score < exact.score)
    }

    @Test(arguments: ["John 3:16", "john 3.16", "John 3 16", "  John 3:16 "])
    func referencesMatchInCommonForms(typed: String) {
        #expect(FlashcardText.referenceMatches(typed, bookName: "John", chapterNumber: 3, verseNumber: 16))
    }

    @Test
    func referencesAcceptShortFormsAndAliases() {
        #expect(FlashcardText.referenceMatches("1 Cor 13:4", bookName: "1 Corinthians", chapterNumber: 13, verseNumber: 4))
        #expect(FlashcardText.referenceMatches("I Corinthians 13:4", bookName: "1 Corinthians", chapterNumber: 13, verseNumber: 4))
        #expect(FlashcardText.referenceMatches("Psalm 23:1", bookName: "Psalms", chapterNumber: 23, verseNumber: 1))
        #expect(FlashcardText.referenceMatches("Gen 1:1", bookName: "Genesis", chapterNumber: 1, verseNumber: 1))
    }

    @Test
    func wrongReferencesDontMatch() {
        #expect(!FlashcardText.referenceMatches("John 3:17", bookName: "John", chapterNumber: 3, verseNumber: 16))
        #expect(!FlashcardText.referenceMatches("1 John 3:16", bookName: "John", chapterNumber: 3, verseNumber: 16))
        #expect(!FlashcardText.referenceMatches("Jn 3:16", bookName: "John", chapterNumber: 3, verseNumber: 16))
        #expect(!FlashcardText.referenceMatches("John", bookName: "John", chapterNumber: 3, verseNumber: 16))
    }

    @Test
    func referenceHintsRevealTheBookThenTheChapter() {
        #expect(FlashcardText.partialReference(bookName: "John", chapterNumber: 3, hints: 0) == nil)
        #expect(FlashcardText.partialReference(bookName: "John", chapterNumber: 3, hints: 1) == "John")
        #expect(FlashcardText.partialReference(bookName: "John", chapterNumber: 3, hints: 2) == "John 3")
    }
}

@MainActor
struct FlashcardSessionTests {
    private let now = Date(timeIntervalSince1970: 1_796_581_800)

    private func session(_ ids: [Int]) -> FlashcardSession<Int> {
        FlashcardSession(cards: ids.map { .init(id: $0, mode: .verse) })
    }

    @Test
    func gotItSetsTheCardAsideAndReturnsItsNewSchedule() {
        let session = session([1, 2])
        let memory = session.grade(gotIt: true, memory: .new, now: now)

        #expect(memory?.level == 1)
        #expect(session.current?.id == 2)
        #expect(session.finished == [1])
        #expect(session.firstTryCount == 1)
        #expect(session.progress == 0.5)
    }

    @Test
    func againBringsTheCardBackAFewCardsLater() {
        let session = session([1, 2, 3, 4, 5])
        session.grade(gotIt: false, memory: .new, now: now)
        #expect(session.queue.map(\.id) == [2, 3, 4, 1, 5])
    }

    @Test
    func onlyTheFirstGradeChangesTheSchedule() {
        let session = session([1])
        let first = session.grade(gotIt: false, memory: .new, now: now)
        let second = session.grade(gotIt: true, memory: first!, now: now)

        #expect(first?.level == 0)
        #expect(second == nil)
        #expect(session.isFinished)
        #expect(session.neededPractice == [1])
        #expect(session.firstTryCount == 0)
    }

    @Test
    func aHintMeansTheCardNeededHelp() {
        let session = session([1])
        let known = FlashcardMemory(level: 3, dueAt: now, practicedAt: now)
        session.useHint()
        let memory = session.grade(gotIt: true, memory: known, now: now)

        #expect(memory?.level == 3)
        #expect(session.neededPractice == [1])
    }

    @Test
    func undoPutsTheCardAndItsScheduleBack() {
        let session = session([1, 2])
        let before = FlashcardMemory(level: 2, dueAt: now, practicedAt: now)
        session.isShowingAnswer = true
        session.grade(gotIt: true, memory: before, now: now)

        let undone = session.undo()
        #expect(undone?.id == 1)
        #expect(undone?.memory == before)
        #expect(session.current?.id == 1)
        #expect(session.finished.isEmpty)
        #expect(session.outcomes.isEmpty)
        #expect(!session.canUndo)
    }

    @Test
    func undoKnowsWhichGradeItTakesBack() {
        let session = session([1, 2])
        #expect(session.lastGradeWasGotIt == nil)
        session.grade(gotIt: false, memory: .new, now: now)
        #expect(session.lastGradeWasGotIt == false)
        session.grade(gotIt: true, memory: .new, now: now)
        #expect(session.lastGradeWasGotIt == true)
    }

    @Test
    func aSessionRemembersItsCardsForAReplay() {
        let session = session([1, 2, 3])
        session.grade(gotIt: true, memory: .new, now: now)
        session.grade(gotIt: false, memory: .new, now: now)
        #expect(session.cards.map(\.id) == [1, 2, 3])
    }

    @Test
    func mixedGivesEachCardARealMode() {
        let cards = FlashcardSession<Int>.cards(for: Array(0..<8), mode: .mixed)
        #expect(cards.allSatisfy { $0.mode != .mixed })
        #expect(Set(cards.map(\.mode)) == Set(FlashcardMode.mixable))
    }

    @Test
    func removedVersesLeaveTheDeck() {
        let session = session([1, 2, 3])
        session.removeCards(notIn: [1, 3])
        #expect(session.queue.map(\.id) == [1, 3])
    }
}

@MainActor
struct FlashcardDeckTests {
    private let now = Date(timeIntervalSince1970: 1_796_581_800)

    private func entry(_ id: Int, due: TimeInterval?, savedDaysAgo: Double = 0, book: String = "John", level: Int = 1) -> FlashcardDeck.Entry<Int> {
        let memory = due.map { FlashcardMemory(level: level, dueAt: now.addingTimeInterval($0), practicedAt: now.addingTimeInterval(-86_400)) } ?? .new
        return .init(id: id, memory: memory, savedAt: now.addingTimeInterval(-savedDaysAgo * 86_400), bookName: book)
    }

    @Test
    func dueAndNewPutsReviewsBeforeNewVersesAndSkipsOnesNotDue() {
        let entries = [
            entry(1, due: -100),
            entry(2, due: 86_400),
            entry(3, due: nil, savedDaysAgo: 5),
            entry(4, due: nil, savedDaysAgo: 1),
            entry(5, due: -10_000)
        ]
        let all = FlashcardDeck.select(from: entries, filter: .due, limit: nil, now: now)
        #expect(Set(all) == [1, 3, 4, 5])

        // With room for three, both reviews go in, then the newest new verse.
        let limited = FlashcardDeck.select(from: entries, filter: .due, limit: 3, now: now)
        #expect(Set(limited) == [1, 4, 5])
    }

    @Test
    func aBookOnlyTakesItsOwnVerses() {
        let entries = [entry(1, due: nil, book: "John"), entry(2, due: nil, book: "Psalms")]
        #expect(FlashcardDeck.select(from: entries, filter: .book("Psalms"), limit: nil, now: now) == [2])
    }

    @Test
    func memorizedTakesOnlyMemorizedVerses() {
        let entries = [
            entry(1, due: 86_400, level: FlashcardScheduler.memorizedLevel),
            entry(2, due: 86_400, level: 1),
            entry(3, due: nil)
        ]
        #expect(FlashcardDeck.select(from: entries, filter: .memorized, limit: nil, now: now) == [1])
    }

    @Test
    func recentlySavedTakesTheNewest() {
        let entries = (0..<15).map { entry($0, due: nil, savedDaysAgo: Double($0)) }
        let ids = FlashcardDeck.select(from: entries, filter: .recentlySaved, limit: nil, now: now)
        #expect(Set(ids) == Set(0..<FlashcardDeckFilter.recentCount))
    }

    @Test
    func countsSeparateDueNewAndMemorized() {
        let entries = [
            entry(1, due: -100),
            entry(2, due: 86_400, level: FlashcardScheduler.memorizedLevel),
            entry(3, due: nil)
        ]
        let counts = FlashcardDeck.counts(for: entries, now: now)
        #expect(counts == FlashcardDeck.Counts(total: 3, due: 1, new: 1, newToday: 1, memorized: 1, nextDue: nil))

        let caughtUp = FlashcardDeck.counts(for: [entries[1]], now: now)
        #expect(caughtUp.nextDue == now.addingTimeInterval(86_400))
    }
}

@MainActor
struct FlashcardPersistenceTests {
    private let now = Date(timeIntervalSince1970: 1_796_581_800)
    /// Held for the test's lifetime: a context doesn't keep its container alive.
    private var containers: [ModelContainer] = []

    private mutating func makeContext() throws -> ModelContext {
        let schema = Schema(AppSchema.models)
        let configuration = ModelConfiguration(
            "FlashcardTests-\(UUID().uuidString)",
            schema: schema,
            isStoredInMemoryOnly: true,
            cloudKitDatabase: .none
        )
        let container = try ModelContainer(for: schema, configurations: [configuration])
        containers.append(container)
        return container.mainContext
    }

    @Test
    mutating func backupsKeepFlashcardProgress() throws {
        let source = try makeContext()
        let favorite = Favorite(bookName: "John", chapterNumber: 3, verseNumber: 16, verseText: "For God so loved")
        let memory = FlashcardMemory(level: 3, dueAt: now.addingTimeInterval(86_400), practicedAt: now)
        favorite.memory = memory
        favorite.memorySkipped = true
        source.insert(favorite)
        source.insert(Favorite(bookName: "Psalms", chapterNumber: 23, verseNumber: 1, verseText: "The LORD"))
        try source.save()

        let backup = try AppBackup.decode(AppBackupMaker.make(in: source, now: now).encoded())
        let destination = try makeContext()
        let plans = ReadingPlanStore(defaults: UserDefaults(suiteName: "FlashcardTests-\(UUID().uuidString)")!, catalog: [], publishesChanges: false)
        _ = try AppBackupRestorer.restore(backup, in: destination, plans: plans)

        let restored = try destination.fetch(FetchDescriptor<Favorite>())
        // A record without a start date restores with its practice date as the start.
        var restoredMemory = memory
        restoredMemory.startedAt = memory.startedAt ?? memory.practicedAt
        #expect(restored.first { $0.bookName == "John" }?.memory == restoredMemory)
        #expect(restored.first { $0.bookName == "John" }?.memorySkipped == true)
        #expect(restored.first { $0.bookName == "Psalms" }?.memorySkipped == false)
        #expect(restored.first { $0.bookName == "Psalms" }?.memory == .new)
    }

    @Test
    func backupsFromBeforeFlashcardProgressStillRead() throws {
        let json = #"{"bookName":"John","chapterNumber":3,"verseNumber":16,"verseText":"For God","translation":"kjv","createdAt":0}"#
        let record = try JSONDecoder().decode(AppBackup.SavedVerseRecord.self, from: Data(json.utf8))
        #expect(record.memoryPracticedAt == nil)
    }

    @Test
    mutating func duplicateFavoritesKeepTheNewestProgress() throws {
        let context = try makeContext()
        let older = Favorite(bookName: "John", chapterNumber: 3, verseNumber: 16, verseText: "For God", createdAt: now.addingTimeInterval(-100))
        older.memory = FlashcardMemory(level: 1, dueAt: now, practicedAt: now.addingTimeInterval(-86_400))
        let newer = Favorite(bookName: "John", chapterNumber: 3, verseNumber: 16, verseText: "For God", createdAt: now)
        let practiced = FlashcardMemory(level: 2, dueAt: now.addingTimeInterval(86_400), practicedAt: now)
        newer.memory = practiced
        context.insert(older)
        context.insert(newer)
        try context.save()

        SwiftDataDeduplicator.run(in: context)

        let remaining = try context.fetch(FetchDescriptor<Favorite>())
        #expect(remaining.count == 1)
        #expect(remaining.first?.createdAt == older.createdAt)
        #expect(remaining.first?.memory == practiced)
    }
}

@MainActor
struct FlashcardDailyLimitTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    /// 2026-12-06 18:30 UTC.
    private let now = Date(timeIntervalSince1970: 1_796_581_800)

    private func newEntry(_ id: Int) -> FlashcardDeck.Entry<Int> {
        .init(id: id, memory: .new, savedAt: now.addingTimeInterval(-Double(id) * 60), bookName: "John")
    }

    /// Practiced for the first time today, and not due again until tomorrow.
    private func startedToday(_ id: Int) -> FlashcardDeck.Entry<Int> {
        let memory = FlashcardMemory(level: 1, dueAt: now.addingTimeInterval(86_400), practicedAt: now, startedAt: now)
        return .init(id: id, memory: memory, savedAt: now, bookName: "John")
    }

    @Test
    func dueAndNewStartsOnlyTodaysShareOfNewVerses() {
        let entries = (1...10).map(newEntry) + [startedToday(100), startedToday(101)]
        let ids = FlashcardDeck.select(from: entries, filter: .due, limit: nil, newPerDay: 5, now: now, calendar: calendar)
        // Five a day, two already started.
        #expect(ids.count == 3)

        let counts = FlashcardDeck.counts(for: entries, newPerDay: 5, now: now, calendar: calendar)
        #expect(counts.new == 10)
        #expect(counts.newToday == 3)
        #expect(counts.hasWorkToday)
    }

    @Test
    func noLimitStartsEveryNewVerse() {
        let entries = (1...10).map(newEntry)
        #expect(FlashcardDeck.select(from: entries, filter: .due, limit: nil, newPerDay: nil, now: now).count == 10)
    }

    @Test
    func otherDecksIgnoreTheDailyLimit() {
        let entries = (1...10).map(newEntry)
        #expect(FlashcardDeck.select(from: entries, filter: .all, limit: nil, newPerDay: 3, now: now).count == 10)
    }

    @Test
    func aVerseRemembersWhenItWasFirstPracticed() {
        let first = FlashcardScheduler.next(after: .new, grade: .gotIt, now: now, calendar: calendar)
        #expect(first.startedAt == now)
        let later = FlashcardScheduler.next(after: first, grade: .again, now: now.addingTimeInterval(86_400 * 5), calendar: calendar)
        #expect(later.startedAt == now)
    }

    @Test
    func skippedVersesNeverComeUpOrCount() {
        var skipped = newEntry(1)
        skipped.isSkipped = true
        let entries = [skipped, newEntry(2)]

        #expect(FlashcardDeck.select(from: entries, filter: .all, limit: nil, now: now) == [2])
        let counts = FlashcardDeck.counts(for: entries, now: now)
        #expect(counts.total == 1)
        #expect(counts.skipped == 1)
        #expect(counts.new == 1)
    }

    @Test
    func markingMemorizedSchedulesAMonthOut() {
        let marked = FlashcardScheduler.markedMemorized(.new, now: now, calendar: calendar)
        #expect(FlashcardScheduler.stage(of: marked) == .memorized)
        let expected = calendar.date(byAdding: .day, value: FlashcardScheduler.intervals[FlashcardScheduler.memorizedLevel], to: calendar.startOfDay(for: now))
        #expect(marked.dueAt == expected)
    }

    @Test
    func nextReviewsReadInDays() {
        let today = calendar.startOfDay(for: now)
        func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: today)! }
        #expect(FlashcardScheduler.nextReviewText(for: day(0), now: now, calendar: calendar) == "Due now")
        #expect(FlashcardScheduler.nextReviewText(for: day(1), now: now, calendar: calendar) == "Tomorrow")
        #expect(FlashcardScheduler.nextReviewText(for: day(7), now: now, calendar: calendar) == "In 7 days")
    }

    @Test
    func theSnapshotCountsWhatIsDueByAGivenTime() throws {
        let snapshot = FlashcardReviewSnapshot(dueDates: [now.addingTimeInterval(86_400), now.addingTimeInterval(-60)], newToday: 2)
        #expect(snapshot.dueCount(at: now) == 1)
        #expect(snapshot.dueCount(at: now.addingTimeInterval(86_400 * 2)) == 2)

        let defaults = try #require(UserDefaults(suiteName: "FlashcardSnapshot-\(UUID().uuidString)"))
        snapshot.save(to: defaults)
        #expect(FlashcardReviewSnapshot.load(from: defaults) == snapshot)
    }
}

@MainActor
struct FlashcardBlankRevealTests {
    @Test
    func anyBlankCanBeFilledOnceAndCountsAsAHint() {
        let session = FlashcardSession(cards: [.init(id: 1, mode: .blanks)])
        session.revealBlank(7)
        session.revealBlank(2)
        session.revealBlank(7)

        #expect(session.revealedBlanks == [2, 7])
        #expect(session.hintsUsed == 2)

        session.grade(gotIt: true, memory: .new)
        #expect(session.revealedBlanks.isEmpty)
        #expect(session.neededPractice == [1])
    }
}
