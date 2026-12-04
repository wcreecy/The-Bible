import Foundation
import Testing
@testable import Bible

@MainActor
struct TwoDeviceSyncScenarioTests {
    private let gameEpoch = 42.0
    private let cutoff = "2025-01-01"

    private func gamePayload(
        epoch: Double,
        answered: Int,
        correct: Int,
        day: String = "2026-10-18"
    ) -> GameStatsLedger.Payload {
        GameStatsLedger.Payload(
            epoch: epoch,
            baseline: .init(),
            contributions: .init(
                counters: [
                    "quizAllTimeAnswered_all": answered,
                    "quizAllTimeCorrect_all": correct
                ],
                maps: [
                    "gamesDailyAnswered": [day: answered],
                    "gamesDailyCorrect": [day: correct]
                ]
            )
        )
    }

    @Test
    func concurrentGameRoundsFromTwoDevicesAreAddedExactlyOnce() {
        let phone = gamePayload(epoch: gameEpoch, answered: 4, correct: 3)
        let tablet = gamePayload(epoch: gameEpoch, answered: 5, correct: 4)

        let phoneThenTablet = GameStatsLedger.mergedTotals(
            payloads: [phone, tablet],
            epoch: gameEpoch,
            cutoff: cutoff
        )
        let tabletThenPhone = GameStatsLedger.mergedTotals(
            payloads: [tablet, phone],
            epoch: gameEpoch,
            cutoff: cutoff
        )

        #expect(phoneThenTablet == tabletThenPhone)
        #expect(phoneThenTablet.counters["quizAllTimeAnswered_all"] == 9)
        #expect(phoneThenTablet.counters["quizAllTimeCorrect_all"] == 7)
        #expect(phoneThenTablet.maps["gamesDailyAnswered"]?["2026-10-18"] == 9)
        #expect(phoneThenTablet.maps["gamesDailyCorrect"]?["2026-10-18"] == 7)
    }

    @Test
    func concurrentTriviaBookStatsFromTwoDevicesAreAddedExactlyOnce() {
        let day = "2026-10-18"
        let phone = GameStatsLedger.Payload(
            epoch: gameEpoch,
            baseline: .init(),
            contributions: .init(
                maps: [
                    "triviaPerBookAnsweredMap": ["John": 2],
                    "triviaPerBookCorrectMap": ["John": 1]
                ],
                nestedMaps: [
                    "triviaPerBookDailyAnswered": [day: ["John": 2]],
                    "triviaPerBookDailyCorrect": [day: ["John": 1]]
                ]
            )
        )
        let tablet = GameStatsLedger.Payload(
            epoch: gameEpoch,
            baseline: .init(),
            contributions: .init(
                maps: [
                    "triviaPerBookAnsweredMap": ["John": 3],
                    "triviaPerBookCorrectMap": ["John": 3]
                ],
                nestedMaps: [
                    "triviaPerBookDailyAnswered": [day: ["John": 3]],
                    "triviaPerBookDailyCorrect": [day: ["John": 3]]
                ]
            )
        )

        let totals = GameStatsLedger.mergedTotals(
            payloads: [phone, tablet],
            epoch: gameEpoch,
            cutoff: cutoff
        )

        #expect(GameStatsLedger.sumMapKeys.contains("triviaPerBookAnsweredMap"))
        #expect(GameStatsLedger.nestedMapKeys.contains("triviaPerBookDailyAnswered"))
        #expect(totals.maps["triviaPerBookAnsweredMap"]?["John"] == 5)
        #expect(totals.maps["triviaPerBookCorrectMap"]?["John"] == 4)
        #expect(totals.nestedMaps["triviaPerBookDailyAnswered"]?[day]?["John"] == 5)
        #expect(totals.nestedMaps["triviaPerBookDailyCorrect"]?[day]?["John"] == 4)
    }

    @Test
    func resetEpochExcludesStaleGamePayloadsFromAnOfflineDevice() {
        let preResetOfflinePhone = gamePayload(epoch: gameEpoch - 1, answered: 100, correct: 90)
        let postResetTablet = gamePayload(epoch: gameEpoch, answered: 2, correct: 2)

        let totals = GameStatsLedger.mergedTotals(
            payloads: [preResetOfflinePhone, postResetTablet],
            epoch: gameEpoch,
            cutoff: cutoff
        )

        #expect(totals.counters["quizAllTimeAnswered_all"] == 2)
        #expect(totals.counters["quizAllTimeCorrect_all"] == 2)
        #expect(totals.maps["gamesDailyAnswered"]?["2026-10-18"] == 2)
    }

    @Test
    func concurrentOfflineReadingEditsConvergeOnBothDevices() {
        let phone = ReadingHistoryArchive(
            cutoff: "2025-01-01",
            books: ["John": ["phone": 300]],
            years: ["2025": 300],
            streakRunAtCutoff: 4,
            bestStreak: 4
        )
        let tablet = ReadingHistoryArchive(
            cutoff: "2025-01-01",
            books: ["John": ["tablet": 180], "Acts": ["tablet": 120]],
            years: ["2025": 300],
            streakRunAtCutoff: 2,
            bestStreak: 5
        )

        var phoneContributions: ReadingHistoryArchive.Contributions = [:]
        var tabletContributions: ReadingHistoryArchive.Contributions = [:]
        let phoneAfterDelivery = ReadingHistoryArchive.merged(
            local: phone,
            remote: tablet,
            localContributions: &phoneContributions
        )
        let tabletAfterDelivery = ReadingHistoryArchive.merged(
            local: tablet,
            remote: phone,
            localContributions: &tabletContributions
        )

        #expect(phoneAfterDelivery == tabletAfterDelivery)
        #expect(phoneAfterDelivery.bookTotals == ["John": 480, "Acts": 120])
        // Year archives represent shared historical snapshots, so they merge by maximum
        // rather than summing the same history twice across devices.
        #expect(phoneAfterDelivery.years["2025"] == 300)
        #expect(phoneAfterDelivery.bestStreak == 5)
    }

    @Test
    func delayedInitialKVSDownloadDefersWritesUntilCloudMergeIsComplete() {
        let delayed = KVSSyncLifecyclePolicy.initialDownloadAction(
            bootstrapComplete: false,
            pendingKeys: ["readingSessions", "quizAllTimeAnswered_all"]
        )
        let establishedInstall = KVSSyncLifecyclePolicy.initialDownloadAction(
            bootstrapComplete: true,
            pendingKeys: ["readingSessions"]
        )
        let settledInstall = KVSSyncLifecyclePolicy.initialDownloadAction(
            bootstrapComplete: true,
            pendingKeys: []
        )

        #expect(delayed == .bootstrapLocalDifferences)
        #expect(establishedInstall == .flushPendingWrites)
        #expect(settledInstall == .mergeOnly)
    }

    @Test
    func firstSyncAndAccountSwitchWaitLongerForTheCloudDownload() {
        let firstSync = KVSSyncLifecyclePolicy.initialDownloadFallbackDelay(
            bootstrapComplete: false, isAccountChange: false
        )
        let accountSwitch = KVSSyncLifecyclePolicy.initialDownloadFallbackDelay(
            bootstrapComplete: true, isAccountChange: true
        )
        let establishedInstall = KVSSyncLifecyclePolicy.initialDownloadFallbackDelay(
            bootstrapComplete: true, isAccountChange: false
        )

        #expect(firstSync == .seconds(12))
        #expect(accountSwitch == .seconds(12))
        #expect(establishedInstall == .seconds(3))
    }

    @Test
    func shortSessionsSettleOnBackgroundOnlyAfterTheMinimumWait() {
        #expect(!KVSSyncLifecyclePolicy.shouldSettleOnBackground(waited: 1))
        #expect(KVSSyncLifecyclePolicy.shouldSettleOnBackground(waited: 3))
        #expect(KVSSyncLifecyclePolicy.shouldSettleOnBackground(waited: 20))
    }

    @Test
    func accountChangeForcesRedownloadAndDropsQueuedWrites() {
        let plan = KVSSyncLifecyclePolicy.accountChangePlan()

        #expect(!plan.initialDownloadComplete)
        #expect(plan.pendingKeys.isEmpty)
        #expect(!plan.permitsBootstrap)
    }

    @Test
    func repeatedArchiveDeliveryIsIdempotent() {
        let phone = ReadingHistoryArchive(
            cutoff: "2025-01-01",
            books: ["John": ["phone": 300]],
            years: ["2025": 300],
            streakRunAtCutoff: 4,
            bestStreak: 4
        )
        let tablet = ReadingHistoryArchive(
            cutoff: "2025-01-01",
            books: ["Acts": ["tablet": 120]],
            years: ["2025": 300],
            streakRunAtCutoff: 2,
            bestStreak: 5
        )
        var contributions: ReadingHistoryArchive.Contributions = [:]

        let firstDelivery = ReadingHistoryArchive.merged(
            local: phone,
            remote: tablet,
            localContributions: &contributions
        )
        let duplicateDelivery = ReadingHistoryArchive.merged(
            local: firstDelivery,
            remote: tablet,
            localContributions: &contributions
        )

        #expect(duplicateDelivery == firstDelivery)
        #expect(duplicateDelivery.bookTotals == ["John": 300, "Acts": 120])
    }

    // MARK: - Reading and prayer reset stamps

    private let resetEpoch = 1_800_000_000.0
    private let payload = Data("fresh".utf8)

    @Test
    func activityRecordedAfterAResetSurvivesADeviceCatchingUp() {
        // The phone reset stats; the tablet recorded new reading and published it stamped with
        // that reset. The laptop was offline and hasn't seen the reset yet.
        let tabletValue = ResetStampedValue.make(payload, epoch: resetEpoch)

        // The stamp itself proves the reset, so the laptop applies it before merging...
        #expect(ResetStampedValue.read(tabletValue, currentEpoch: resetEpoch - 100)
            == .newerReset(epoch: resetEpoch, payload: payload))
        // ...and afterwards merges the tablet's new reading instead of deleting it.
        #expect(ResetStampedValue.read(tabletValue, currentEpoch: resetEpoch) == .current(payload))
    }

    @Test
    func valuesFromBeforeAResetAreIgnored() {
        let offlineValue = ResetStampedValue.make(payload, epoch: resetEpoch - 100)

        #expect(ResetStampedValue.read(offlineValue, currentEpoch: resetEpoch) == .stale)
    }

    @Test
    func unstampedValuesAreKeptOnlyUntilTheFirstReset() {
        // Values published before stamping merge as they always did...
        #expect(ResetStampedValue.read(payload, currentEpoch: 0) == .current(payload))
        // ...but after a reset there's no telling whether they predate it.
        #expect(ResetStampedValue.read(payload, currentEpoch: resetEpoch) == .stale)
    }

    @Test
    func aMissingOrUnreadableValueIsNotADeletion() {
        #expect(ResetStampedValue.read(nil, currentEpoch: resetEpoch) == .missing)
        #expect(ResetStampedValue.read(["unexpected": 1], currentEpoch: resetEpoch) == .missing)
    }

    @Test
    func stampedValuesSurviveAPropertyListRoundTrip() throws {
        // iCloud key-value storage keeps values as property lists.
        let stamped = ResetStampedValue.make(payload, epoch: resetEpoch)
        let data = try PropertyListSerialization.data(fromPropertyList: stamped, format: .binary, options: 0)
        let restored = try PropertyListSerialization.propertyList(from: data, format: nil)

        #expect(ResetStampedValue.read(restored, currentEpoch: resetEpoch) == .current(payload))
    }

    @Test
    func resetEpochOnlyAppliesOnceAndNeverForOlderCloudData() {
        #expect(KVSSyncLifecyclePolicy.shouldApplyReset(remoteEpoch: 100, lastSeenEpoch: 99))
        #expect(!KVSSyncLifecyclePolicy.shouldApplyReset(remoteEpoch: 100, lastSeenEpoch: 100))
        #expect(!KVSSyncLifecyclePolicy.shouldApplyReset(remoteEpoch: 99, lastSeenEpoch: 100))
        #expect(!KVSSyncLifecyclePolicy.shouldApplyReset(remoteEpoch: 0, lastSeenEpoch: -1))
    }

    @Test
    func newResetEpochIsLaterThanAnySeenEvenWithAClockBehind() {
        // A correct clock uses the current time.
        #expect(KVSSyncLifecyclePolicy.nextResetEpoch(now: 500, lastSeenEpoch: 100, remoteEpoch: 200) == 500)
        // A clock behind a reset made on another device still produces a later epoch, which
        // every device then applies.
        let afterRemote = KVSSyncLifecyclePolicy.nextResetEpoch(now: 500, lastSeenEpoch: 100, remoteEpoch: 900)
        #expect(KVSSyncLifecyclePolicy.shouldApplyReset(remoteEpoch: afterRemote, lastSeenEpoch: 900))
        let afterLocal = KVSSyncLifecyclePolicy.nextResetEpoch(now: 500, lastSeenEpoch: 900, remoteEpoch: 0)
        #expect(KVSSyncLifecyclePolicy.shouldApplyReset(remoteEpoch: afterLocal, lastSeenEpoch: 900))
    }

    // MARK: - Review Round history

    private func miss(
        _ questionID: String?,
        game: MissedGameQuestionStore.Entry.Game = .bibleQuiz,
        daysAgo: Double = 1
    ) -> MissedGameQuestionStore.Entry {
        MissedGameQuestionStore.Entry(
            id: UUID(),
            game: game,
            bookNames: ["John"],
            chapterNumber: 3,
            topic: "Test",
            questionID: questionID,
            date: Date().addingTimeInterval(-daysAgo * 86_400)
        )
    }

    @Test
    func missesFromTwoDevicesAreCombinedWithoutDuplicates() {
        let shared = miss("q1")
        let phone = MissedGameQuestionStore(entries: [shared, miss("q2")])
        let tablet = MissedGameQuestionStore(entries: [shared, miss("q3")])

        let changed = phone.merge(tablet.cloudPayload())

        #expect(changed)
        #expect(Set(phone.questionIDsForReview(game: .bibleQuiz, count: 10)) == ["q1", "q2", "q3"])
        // Merging the same payload again changes nothing.
        #expect(!phone.merge(tablet.cloudPayload()))
    }

    @Test
    func aQuestionRescheduledOnOneDeviceIsNotImmediatelyDueOnTheOther() {
        let oldMiss = miss("q1", daysAgo: 3)
        let phone = MissedGameQuestionStore(entries: [oldMiss])
        let tablet = MissedGameQuestionStore(entries: [oldMiss])

        phone.resolveReviewQuestion(game: .bibleQuiz, questionID: "q1")
        tablet.merge(phone.cloudPayload())
        phone.merge(tablet.cloudPayload())

        #expect(tablet.questionIDsForReview(game: .bibleQuiz).isEmpty)
        #expect(phone.questionIDsForReview(game: .bibleQuiz).isEmpty)
    }

    @Test
    func aQuestionMissedAgainAfterBeingRetiredComesBackForReview() {
        let phone = MissedGameQuestionStore(entries: [], tombstones: [
            .init(game: .bibleQuiz, questionID: "q1", date: Date().addingTimeInterval(-2 * 86_400))
        ])
        let tablet = MissedGameQuestionStore(entries: [miss("q1", daysAgo: 1)])

        phone.merge(tablet.cloudPayload())

        #expect(phone.questionIDsForReview(game: .bibleQuiz) == ["q1"])
    }

    @Test
    func triviaQuestionIDsFromAnOlderQuestionSetAreNotReplayed() {
        var payload = MissedGameQuestionStore(entries: [miss("12", game: .bibleTrivia)]).cloudPayload()
        payload.triviaQuestionSetVersion = 1
        let store = MissedGameQuestionStore(entries: [])

        store.merge(payload)

        #expect(store.reviewCount(for: .bibleTrivia) == 0)
        // The miss still counts toward study recommendations.
        #expect(store.mostMissedChapter(minimumMisses: 1)?.bookName == "John")
    }

    @Test
    func clearingReviewHistoryRemovesMissesAndRetirements() {
        let store = MissedGameQuestionStore(entries: [miss("q1"), miss("q2")])
        store.resolveReviewQuestion(game: .bibleQuiz, questionID: "q1")
        #expect(!store.isEmpty)

        store.clearAll()

        #expect(store.isEmpty)
        #expect(store.reviewableModes(minimumQuestions: 1).isEmpty)
        #expect(store.cloudPayload().entries.isEmpty)
        #expect(store.cloudPayload().tombstones.isEmpty)
    }

    @Test
    func publishedReviewHistoryStaysWellUnderTheICloudQuota() throws {
        let entries = (0..<500).map { miss("question-\($0)", daysAgo: Double($0) / 10) }
        let payload = MissedGameQuestionStore(entries: entries).cloudPayload()
        let size = try JSONEncoder().encode(payload).count

        #expect(payload.entries.count <= 300)
        #expect(size < 120 * 1_024)
    }

    /// Folding inactive installations into the retired ledger must leave every total as it
    /// was: sums still add up, best streaks and solved days keep their maximum, and the
    /// shared pre-ledger baseline isn't counted twice.
    @Test
    func retiringInactiveLedgersKeepsEveryTotal() throws {
        let day = "2026-10-18"
        let streakKey = try #require(GameStatsLedger.counterKeys.sorted().first { $0.contains("BestStreak") })
        let solvedKey = try #require(GameStatsLedger.maxMapKeys.sorted().first)
        let nestedKey = try #require(GameStatsLedger.nestedMapKeys.sorted().first)

        func ledger(answered: Int, streak: Int, solved: Int, books: Int, baseline: Int) -> GameStatsLedger.Payload {
            GameStatsLedger.Payload(
                epoch: gameEpoch,
                baseline: .init(counters: ["quizAllTimeAnswered_all": baseline]),
                contributions: .init(
                    counters: ["quizAllTimeAnswered_all": answered, streakKey: streak],
                    maps: ["gamesDailyAnswered": [day: answered], solvedKey: [day: solved]],
                    nestedMaps: [nestedKey: [day: ["John": books]]]
                )
            )
        }

        let active = ledger(answered: 4, streak: 3, solved: 1, books: 2, baseline: 10)
        let oldPhone = ledger(answered: 6, streak: 7, solved: 1, books: 5, baseline: 12)
        let oldTablet = ledger(answered: 2, streak: 5, solved: 0, books: 1, baseline: 8)

        let before = GameStatsLedger.mergedTotals(
            payloads: [active, oldPhone, oldTablet],
            epoch: gameEpoch,
            cutoff: cutoff
        )

        let empty = GameStatsLedger.Payload(
            epoch: gameEpoch,
            baseline: .init(),
            contributions: .init(),
            retiredInstallations: []
        )
        let retired = GameStatsLedger.folding(oldTablet, into: GameStatsLedger.folding(oldPhone, into: empty))
        let after = GameStatsLedger.mergedTotals(payloads: [active, retired], epoch: gameEpoch, cutoff: cutoff)

        #expect(after == before)
        #expect(after.counters["quizAllTimeAnswered_all"] == 12 + 4 + 6 + 2)
        #expect(after.counters[streakKey] == 7)
        #expect(after.maps[solvedKey]?[day] == 1)
        #expect(after.nestedMaps[nestedKey]?[day]?["John"] == 8)
    }

    /// Each reading key keeps the merge rule it shipped with. Changing one changes how
    /// devices combine each other's data, so it should be a deliberate edit here too.
    /// Reading time isn't in the table: it syncs as a record per device, and the shared
    /// keys older versions wrote for it are folded into the retired record and removed.
    @Test
    func everyReadingStatsKeyHasItsMergeRule() {
        typealias Coordinator = iCloudSyncCoordinator
        let rules = Dictionary(uniqueKeysWithValues: Coordinator.bibleStatsSyncTable.map {
            ($0.key, "\($0.rule)\($0.isChapterProgress ? " progress" : "")")
        })
        #expect(rules == [
            Coordinator.stats_keyVisitedChapters: "unionSet progress",
            Coordinator.stats_keyLastRead: "lastRead",
            Coordinator.stats_keySeenVersesByChapter: "seenVerses progress",
            Coordinator.stats_keyChapterCompletionDates: "earliestDateMap progress",
            Coordinator.stats_keyChapterResetDates: "latestDateMap progress",
            Coordinator.stats_keySeenVersesUpdatedAt: "latestDateMap progress",
            Coordinator.stats_keyReadingHistoryArchive: "archive"
        ])
        #expect(Set(Coordinator.readingLedger.sharedKeys) == [
            BibleStatsStore.Defaults.keyReadingContributions,
            BibleStatsStore.Defaults.keyTotals,
            BibleStatsStore.Defaults.keyDailyTotals,
            BibleStatsStore.Defaults.keyDailyTotalsByBook
        ])
        #expect(Set(Coordinator.readingLedger.sharedKeys).isDisjoint(with: Coordinator.bibleStatsKeys))
        #expect(Coordinator.bibleStatsKeys.count == rules.count)
    }
}
