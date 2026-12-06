import Foundation
import SwiftData
import Testing
@testable import Bible

@MainActor
struct PrayerSessionBuilderTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let calendar = Calendar(identifier: .gregorian)

    /// Held for the test's lifetime: a context doesn't keep its container alive.
    private let container: ModelContainer

    init() throws {
        let schema = Schema([PrayerList.self, PrayerTopic.self])
        let configuration = ModelConfiguration(
            "PrayerListTests-\(UUID().uuidString)",
            schema: schema,
            isStoredInMemoryOnly: true,
            // The test host has the iCloud entitlement; keep the account's data out.
            cloudKitDatabase: .none
        )
        container = try ModelContainer(for: schema, configurations: [configuration])
    }

    private func makeContext() throws -> ModelContext {
        container.mainContext
    }

    private func topic(
        _ title: String,
        createdDaysAgo: Int = 10,
        prayedDaysAgo: Int? = nil,
        in context: ModelContext,
        list: PrayerList? = nil,
        position: Int = 0
    ) -> PrayerTopic {
        let topic = PrayerTopic(title: title, list: list)
        topic.sortOrder = position
        topic.createdAt = now.addingTimeInterval(TimeInterval(-createdDaysAgo * 86_400))
        topic.lastPrayedAt = prayedDaysAgo.map { now.addingTimeInterval(TimeInterval(-$0 * 86_400)) }
        context.insert(topic)
        return topic
    }

    @Test func suggestionsPickNeverPrayedThenLeastRecent() throws {
        let context = try makeContext()
        let recent = (0..<4).map { topic("Recent \($0)", prayedDaysAgo: 1, in: context, position: $0) }
        let stale = topic("Stale", prayedDaysAgo: 9, in: context, position: 4)
        let never = topic("Never", in: context, position: 5)

        let titles = PrayerSessionBuilder.suggested(from: recent + [stale, never], now: now, calendar: calendar).map(\.title)

        #expect(titles.count == PrayerSessionBuilder.suggestedCount)
        #expect(titles.contains("Never") && titles.contains("Stale"))
    }

    @Test func sessionsFollowThePrayerListOrder() throws {
        let context = try makeContext()
        let church = PrayerList(name: "Church", sortOrder: 1)
        let family = PrayerList(name: "Family", sortOrder: 0)
        context.insert(church)
        context.insert(family)
        let pastor = topic("Pastor", prayedDaysAgo: 30, in: context, list: church)
        let dad = topic("Dad", in: context, list: family, position: 1)
        let mom = topic("Mom", prayedDaysAgo: 1, in: context, list: family, position: 0)
        mom.isPinned = true
        let other = topic("Other", in: context)

        let titles = PrayerSessionBuilder.inListOrder([other, pastor, dad, mom]).map(\.title)

        #expect(titles == ["Mom", "Dad", "Pastor", "Other"])
    }

    @Test func everySessionTopicsAreAddedBeyondTheFiveAndUpcomingCountsTowardIt() throws {
        let context = try makeContext()
        var topics = (0..<8).map { topic("Topic \($0)", prayedDaysAgo: $0 + 1, in: context) }
        let pinned = topic("Pinned", prayedDaysAgo: 0, in: context)
        pinned.isPinned = true
        let surgery = topic("Surgery", prayedDaysAgo: 0, in: context)
        surgery.eventDate = now.addingTimeInterval(2 * 86_400)
        let farOff = topic("Far off", prayedDaysAgo: 0, in: context)
        farOff.eventDate = now.addingTimeInterval(30 * 86_400)
        topics += [pinned, surgery, farOff]

        let suggested = PrayerSessionBuilder.suggested(from: topics, now: now, calendar: calendar)

        #expect(suggested.contains { $0.title == "Pinned" })
        #expect(suggested.contains { $0.title == "Surgery" })
        #expect(suggested.count == PrayerSessionBuilder.suggestedCount + 1)
        #expect(!suggested.contains { $0.title == "Far off" })
    }

    @Test func scheduledPrioritiesShareTheFiveAndLeaveTwoForRotation() throws {
        let context = try makeContext()
        let scheduled = (0..<5).map { index in
            let request = topic("Next \(index)", in: context, position: index)
            request.isForNextSession = true
            return request
        }
        let rotation = (0..<4).map { topic("Rotation \($0)", in: context, position: 10 + $0) }
        let picked = PrayerSessionBuilder.suggested(from: scheduled + rotation, now: now, calendar: calendar)
        #expect(picked.count == PrayerSessionBuilder.suggestedCount)
        #expect(picked.filter(\.isForNextSession).count == PrayerSessionBuilder.suggestedCount - PrayerSessionBuilder.rotationSlots)
        #expect(picked.filter { !$0.isForNextSession }.count == PrayerSessionBuilder.rotationSlots)
    }

    @Test func prioritiesFillTheFiveWhenNothingIsWaitingItsTurn() throws {
        let context = try makeContext()
        let scheduled = (0..<7).map { index in
            let request = topic("Next \(index)", in: context, position: index)
            request.isForNextSession = true
            return request
        }
        let picked = PrayerSessionBuilder.suggested(from: scheduled, now: now, calendar: calendar)
        #expect(picked.count == PrayerSessionBuilder.suggestedCount)
    }

    @Test func everyDayListTopicsGrowTheSuggestionsLikeEverySession() throws {
        let context = try makeContext()
        let family = PrayerList(name: "Family", sortOrder: 0)
        family.suggestion = .everyDay
        context.insert(family)
        let familyTopics = (0..<4).map { topic("Family \($0)", in: context, list: family, position: $0) }
        let rotation = (0..<8).map { topic("Rotation \($0)", in: context, position: 10 + $0) }
        let picked = PrayerSessionBuilder.suggested(from: familyTopics + rotation, now: now, calendar: calendar)
        #expect(picked.count == PrayerSessionBuilder.maxSuggestedCount)
        #expect(familyTopics.allSatisfy { family in picked.contains { $0.identifier == family.identifier } })
    }

    /// Three Every Session topics plus the app's 5 make 8; a fourth takes one of the app's
    /// places, so it's still 8.
    @Test(arguments: [(0, 5), (1, 6), (3, 8), (4, 8), (6, 8)])
    func everySessionTopicsGrowTheSuggestionsUpToEight(everySession: Int, expected: Int) throws {
        let context = try makeContext()
        let pinned = (0..<everySession).map { index in
            let request = topic("Pinned \(index)", in: context, position: index)
            request.frequency = .everySession
            return request
        }
        let rotation = (0..<10).map { topic("Rotation \($0)", in: context, position: 20 + $0) }
        let picked = PrayerSessionBuilder.suggested(from: pinned + rotation, now: now, calendar: calendar)
        #expect(picked.count == expected)
        #expect(picked.filter(\.isPinned).count == everySession)
    }

    @Test func eightOrMoreEverySessionTopicsAreAllIncludedWithNoPicks() throws {
        let context = try makeContext()
        let pinned = (0..<9).map { index in
            let request = topic("Pinned \(index)", in: context, position: index)
            request.frequency = .everySession
            return request
        }
        let rotation = (0..<5).map { topic("Rotation \($0)", in: context, position: 20 + $0) }
        let picked = PrayerSessionBuilder.suggested(from: pinned + rotation, now: now, calendar: calendar)
        #expect(picked.count == 9)
        #expect(picked.allSatisfy { $0.isPinned })
    }

    @Test func summaryAsksOnlyAboutViewedTopicsThatWerentMarked() throws {
        let context = try makeContext()
        let marked = topic("Marked", in: context)
        let viewed = topic("Viewed", in: context)
        let unseen = topic("Unseen", in: context)
        let unmarked = PrayerSessionWrapUp.unmarked(
            [marked, viewed, unseen],
            viewed: [marked.identifier, viewed.identifier],
            prayed: [marked.identifier]
        )
        #expect(unmarked.map(\.title) == ["Viewed"])
    }

    @Test func summaryShowsOnceATopicIsReachedEvenWithNothingMarked() {
        #expect(!PrayerSessionWrapUp.showsSummary(prayed: [], viewed: []))
        #expect(PrayerSessionWrapUp.showsSummary(prayed: [], viewed: ["a"]))
        #expect(PrayerSessionWrapUp.showsSummary(prayed: ["a"], viewed: []))
    }

    @Test func eightAlwaysSuggestedTopicsFillTheSession() throws {
        let context = try makeContext()
        let pinned = (0..<7).map { index in
            let request = topic("Pinned \(index)", in: context, position: index)
            request.frequency = .everySession
            return request
        }
        let other = topic("Other", in: context, position: 20)
        #expect(!PrayerSessionBuilder.alwaysSuggestedFillsSession(pinned + [other], now: now))
        other.frequency = .everySession
        #expect(PrayerSessionBuilder.alwaysSuggestedFillsSession(pinned + [other], now: now))
    }

    @Test func rotationWalksDownTheListInOrderThenStartsOver() throws {
        let context = try makeContext()
        let family = PrayerList(name: "Family", sortOrder: 0)
        context.insert(family)
        // Added in the reverse of their list order, so creation date can't be what decides.
        let topics = (0..<12).map { index in
            topic("Family \(index)", createdDaysAgo: index, in: context, list: family, position: index)
        }
        var day = now
        var seen: [[String]] = []
        for _ in 0..<3 {
            let picked = PrayerSessionBuilder.suggested(from: topics, now: day, calendar: calendar)
            seen.append(picked.map(\.title))
            picked.forEach { $0.markPrayed(at: day) }
            day = day.addingTimeInterval(86_400)
        }
        #expect(seen[0] == (0..<5).map { "Family \($0)" })
        #expect(seen[1] == (5..<10).map { "Family \($0)" })
        // The last two, then back to the top of the list.
        #expect(seen[2] == ["Family 0", "Family 1", "Family 2", "Family 10", "Family 11"])
    }

    @Test func prioritiesLeaveTwoRotationSlotsAcrossLists() throws {
        let context = try makeContext()
        let family = PrayerList(name: "Family", sortOrder: 0)
        let church = PrayerList(name: "Church", sortOrder: 1)
        context.insert(family)
        context.insert(church)
        let priorities = (0..<6).map { index in
            let request = topic("Priority \(index)", in: context)
            request.frequency = .everySession
            return request
        }
        let familyRequest = topic("Family request", in: context, list: family)
        let churchRequest = topic("Church request", in: context, list: church)
        let picked = PrayerSessionBuilder.suggested(
            from: priorities + [familyRequest, churchRequest], now: now, calendar: calendar
        )
        #expect(picked.count == 8)
        #expect(picked.contains { $0.identifier == familyRequest.identifier })
        #expect(picked.contains { $0.identifier == churchRequest.identifier })
    }

    @Test func excludingAutomaticAdditionsOnlyAffectsThisSession() throws {
        let context = try makeContext()
        let chosen = topic("Chosen", in: context)
        let priority = topic("Priority", in: context)
        priority.frequency = .everySession
        let selection = PrayThroughSelection(mode: .topics, topicIDs: [chosen.identifier])
        let picked = PrayerSessionBuilder.topics(
            for: selection, from: [chosen, priority], now: now,
            excluding: [priority.identifier]
        )
        #expect(picked.map(\.identifier) == [chosen.identifier])
        #expect(priority.isPinned)
        #expect(PrayerSessionBuilder.topics(for: selection, from: [chosen, priority], now: now).count == 2)
    }

    @Test func excludingEverythingDoesNotRefillTheSession() throws {
        let context = try makeContext()
        let request = topic("Request", in: context)
        let picked = PrayerSessionBuilder.topics(
            for: PrayThroughSelection(), from: [request], now: now,
            excluding: [request.identifier]
        )
        #expect(picked.isEmpty)
        #expect(request.prayedCount == 0)
        #expect(request.isActive)
    }

    @Test func skippedRequestsCanLeaveNoEligibleSession() throws {
        let context = try makeContext()
        let request = topic("Request", in: context)
        request.skipToday(now: now, calendar: calendar)
        #expect(PrayerSessionBuilder.topics(for: PrayThroughSelection(), from: [request], now: now).isEmpty)
    }

    @Test func starterPromptsAreTemporaryAndDoNotCreatePrayerLists() throws {
        let context = try makeContext()
        let plan = PrayerSessionPlan.starter()
        #expect(plan.isStarter)
        #expect(plan.topics.map(\.category) == [.thanksgiving, .forgiveness, .love, .general])
        #expect(plan.topics.allSatisfy { $0.modelContext == nil && $0.prayedCount == 0 })
        #expect(try context.fetchCount(FetchDescriptor<PrayerTopic>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<PrayerList>()) == 0)
    }

    @Test func starterChoiceWinsEvenWhenRequestsExist() throws {
        let context = try makeContext()
        let request = topic("Request", in: context)
        let choice = PrayerSetupChoice(minutes: nil, isGuided: true, usesStarterSession: true)
        let plan = PrayerSessionPlan.plan(for: choice, selection: PrayThroughSelection(), from: [request], now: now, calendar: calendar)
        #expect(plan?.isStarter == true)
        #expect(plan?.topics.count == 4)
    }

    @Test func excludingEveryRequestLeavesNoPlanUntilTheStarterIsChosen() throws {
        let context = try makeContext()
        let request = topic("Request", in: context)
        var choice = PrayerSetupChoice(minutes: nil, isGuided: true, excludedTopicIDs: [request.identifier])
        #expect(PrayerSessionPlan.plan(for: choice, selection: PrayThroughSelection(), from: [request], now: now, calendar: calendar) == nil)
        choice.usesStarterSession = true
        #expect(PrayerSessionPlan.plan(for: choice, selection: PrayThroughSelection(), from: [request], now: now, calendar: calendar)?.isStarter == true)
    }

    @Test func setupPlanUsesRequestsMinusExclusions() throws {
        let context = try makeContext()
        let kept = topic("Kept", in: context)
        let dropped = topic("Dropped", in: context)
        let choice = PrayerSetupChoice(minutes: 10, isGuided: true, excludedTopicIDs: [dropped.identifier])
        let plan = PrayerSessionPlan.plan(for: choice, selection: PrayThroughSelection(), from: [kept, dropped], now: now, calendar: calendar)
        #expect(plan?.isStarter == false)
        #expect(plan?.topics.map(\.identifier) == [kept.identifier])
    }

    @Test func quickAddDraftSurvivesUntilItIsCleared() {
        var drafts = PrayerQuickAddDrafts()
        drafts.setText("  Mom's surgery ", for: "family")
        drafts.setText("Pastor", for: "church")
        // Opening details, cancelling, or a failed save only reads the draft.
        #expect(drafts.title(for: "family") == "Mom's surgery")
        #expect(drafts.text(for: "family") == "  Mom's surgery ")
        // A successful save clears only that list's draft.
        drafts.clear(for: "family")
        #expect(drafts.title(for: "family") == nil)
        #expect(drafts.text(for: "church") == "Pastor")
    }

    @Test func blankQuickAddDraftHasNoTitle() {
        var drafts = PrayerQuickAddDrafts()
        drafts.setText(" \n ", for: "family")
        #expect(drafts.title(for: "family") == nil)
    }

    @Test func onlyWhenTriggeredStaysOutOfSuggestionsButCanBeChosen() throws {
        let context = try makeContext()
        let triggered = topic("Reminder", in: context)
        triggered.frequency = .onlyWhenTriggered
        let regular = topic("Regular", in: context)

        let suggested = PrayerSessionBuilder.suggested(
            from: [triggered, regular], now: now, calendar: calendar
        )
        #expect(suggested.map(\.identifier) == [regular.identifier])

        let selection = PrayThroughSelection(mode: .topics, topicIDs: [triggered.identifier])
        let chosen = PrayerSessionBuilder.topics(
            for: selection, from: [triggered, regular], now: now, calendar: calendar
        )
        #expect(chosen.map(\.identifier) == [triggered.identifier])

        triggered.eventDate = now
        let dated = PrayerSessionBuilder.suggested(
            from: [triggered, regular], now: now, calendar: calendar
        )
        #expect(dated.contains { $0.identifier == triggered.identifier })
    }

    @Test func keptOutTopicWithDaysComesUpOnlyOnThoseDays() throws {
        let context = try makeContext()
        let church = topic("Our church", in: context)
        church.frequency = .onlyWhenTriggered
        church.prayerWeekdays = [calendar.component(.weekday, from: now)]
        let regular = topic("Regular", in: context)

        let today = PrayerSessionBuilder.suggested(from: [church, regular], now: now, calendar: calendar)
        #expect(today.contains { $0.identifier == church.identifier })

        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now)!
        let later = PrayerSessionBuilder.suggested(from: [church, regular], now: tomorrow, calendar: calendar)
        #expect(!later.contains { $0.identifier == church.identifier })
    }

    @Test func bulkEntryPreservesRequestsAndIgnoresBlankLines() {
        #expect(PrayerBulkEntry.titles(from: "  Mom's surgery\r\n\nWisdom for doctors\nMom's surgery  ")
            == ["Mom's surgery", "Wisdom for doctors", "Mom's surgery"])
        #expect(PrayerBulkEntry.titles(from: " \n\t\r\n").isEmpty)
    }

    @Test func answeredTopicsAreNeverSuggested() throws {
        let context = try makeContext()
        let answered = topic("Answered", in: context)
        answered.markAnswered(at: now)
        let open = topic("Open", in: context)

        let suggested = PrayerSessionBuilder.suggested(from: [answered, open], now: now, calendar: calendar)

        #expect(suggested.map(\.title) == ["Open"])
    }

    @Test func listSelectionIncludesPinnedFromOtherLists() throws {
        let context = try makeContext()
        let family = PrayerList(name: "Family", sortOrder: 0)
        let church = PrayerList(name: "Church", sortOrder: 1)
        context.insert(family)
        context.insert(church)
        let mom = topic("Mom", in: context, list: family)
        let pastor = topic("Pastor", in: context, list: church)
        let spouse = topic("Spouse", in: context, list: church)
        spouse.isPinned = true

        var selection = PrayThroughSelection(mode: .lists)
        selection.listIDs = [family.identifier]
        let titles = PrayerSessionBuilder.topics(for: selection, from: [mom, pastor, spouse], now: now, calendar: calendar).map(\.title)

        #expect(titles == ["Mom", "Spouse"])
    }

    @Test func nextSessionTopicJoinsAnySessionUntilPrayedFor() throws {
        let context = try makeContext()
        let family = PrayerList(name: "Family", sortOrder: 0)
        let church = PrayerList(name: "Church", sortOrder: 1)
        context.insert(family)
        context.insert(church)
        let mom = topic("Mom", in: context, list: family)
        let pastor = topic("Pastor", prayedDaysAgo: 0, in: context, list: church)
        pastor.isForNextSession = true
        // Enough long-waiting topics that the suggestions wouldn't otherwise reach Pastor.
        let others = (0..<6).map { topic("Other \($0)", in: context, position: $0) }

        var selection = PrayThroughSelection(mode: .lists)
        selection.listIDs = [family.identifier]
        #expect(PrayerSessionBuilder.topics(for: selection, from: [mom, pastor], now: now, calendar: calendar).map(\.title) == ["Mom", "Pastor"])
        #expect(PrayerSessionBuilder.suggested(from: [mom, pastor] + others, now: now, calendar: calendar).contains { $0.title == "Pastor" })

        pastor.markPrayed(at: now)
        #expect(!pastor.isForNextSession)
        #expect(pastor.isActive)
        #expect(PrayerSessionBuilder.topics(for: selection, from: [mom, pastor], now: now, calendar: calendar).map(\.title) == ["Mom"])
    }

    @Test func prayOnceTopicJoinsTheNextSessionThenArchives() throws {
        let context = try makeContext()
        let interview = topic("Interview", prayedDaysAgo: 0, in: context)
        interview.archivesWhenPrayed = true
        let others = (0..<6).map { topic("Other \($0)", in: context, position: $0) }

        #expect(PrayerSessionBuilder.suggested(from: [interview] + others, now: now, calendar: calendar).contains { $0.title == "Interview" })

        interview.markPrayed(at: now)
        #expect(interview.isArchived)
        #expect(!interview.archivesWhenPrayed)
        #expect(interview.prayedCount == 1)

        // Answered in the session: it goes to Answered Prayers, not Archived.
        let job = topic("Job", in: context)
        job.archivesWhenPrayed = true
        job.markPrayed(at: now)
        job.markAnswered(at: now)
        #expect(job.isAnswered && !job.isArchived)
    }

    @Test func weekdayTopicIsInEverySessionOnItsDaysOnly() throws {
        let context = try makeContext()
        let family = PrayerList(name: "Family", sortOrder: 0)
        let church = PrayerList(name: "Church", sortOrder: 1)
        context.insert(family)
        context.insert(church)
        let mom = topic("Mom", in: context, list: family)
        let pastor = topic("Pastor", prayedDaysAgo: 0, in: context, list: church)
        let today = calendar.component(.weekday, from: now)
        pastor.prayerWeekdays = [today]

        var selection = PrayThroughSelection(mode: .lists)
        selection.listIDs = [family.identifier]
        #expect(PrayerSessionBuilder.topics(for: selection, from: [mom, pastor], now: now, calendar: calendar).map(\.title) == ["Mom", "Pastor"])

        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now)!
        #expect(PrayerSessionBuilder.topics(for: selection, from: [mom, pastor], now: tomorrow, calendar: calendar).map(\.title) == ["Mom"])
    }

    @Test func frequencyIsOneChoiceOverItsFields() throws {
        let context = try makeContext()
        let mom = topic("Mom", in: context)
        #expect(mom.frequency == .rotation)

        mom.frequency = .once
        #expect(mom.archivesWhenPrayed && !mom.isPinned && !mom.isForNextSession)
        mom.frequency = .everySession
        #expect(mom.isPinned && !mom.archivesWhenPrayed)
        mom.frequency = .nextSession
        #expect(mom.isForNextSession && !mom.isPinned)
        mom.markPrayed(at: now)
        #expect(mom.frequency == .rotation)
    }

    @Test func allTopicsPraysThroughEveryActiveTopicInListOrder() throws {
        let context = try makeContext()
        let family = PrayerList(name: "Family", sortOrder: 0)
        let church = PrayerList(name: "Church", sortOrder: 1)
        context.insert(family)
        context.insert(church)
        let pastor = topic("Pastor", prayedDaysAgo: 0, in: context, list: church)
        let mom = topic("Mom", prayedDaysAgo: 0, in: context, list: family)
        let other = topic("Other", in: context)
        let answered = topic("Answered", in: context, list: family)
        answered.markAnswered(at: now)
        let extras = (0..<6).map { topic("Extra \($0)", prayedDaysAgo: 1, in: context, list: church, position: $0 + 1) }

        let titles = PrayerSessionBuilder.topics(for: PrayThroughSelection(mode: .all), from: [pastor, mom, other, answered] + extras, now: now, calendar: calendar).map(\.title)

        #expect(titles == ["Mom", "Pastor"] + extras.map(\.title) + ["Other"])
    }

    @Test func selectionThatMatchesNothingFallsBackToSuggestions() throws {
        let context = try makeContext()
        let mom = topic("Mom", in: context)

        var selection = PrayThroughSelection(mode: .topics)
        selection.topicIDs = ["deleted-topic"]
        let titles = PrayerSessionBuilder.topics(for: selection, from: [mom], now: now, calendar: calendar).map(\.title)

        #expect(titles == ["Mom"])
    }

    @Test func fallbackIsReportedOnlyWhenAChoiceMatchesNothing() throws {
        let context = try makeContext()
        let family = PrayerList(name: "Family")
        context.insert(family)
        let mom = topic("Mom", in: context, list: family)

        var lists = PrayThroughSelection(mode: .lists)
        #expect(PrayerSessionBuilder.fallsBackToSuggestions(for: lists, from: [mom], now: now))
        lists.listIDs = [family.identifier]
        #expect(!PrayerSessionBuilder.fallsBackToSuggestions(for: lists, from: [mom], now: now))
        mom.markAnswered(at: now)
        #expect(PrayerSessionBuilder.fallsBackToSuggestions(for: lists, from: [mom], now: now))
        #expect(!PrayerSessionBuilder.fallsBackToSuggestions(for: PrayThroughSelection(), from: [mom], now: now))
    }

    @Test func suggestionsTakeTurnsAcrossLists() throws {
        let context = try makeContext()
        let church = PrayerList(name: "Church", sortOrder: 0)
        let family = PrayerList(name: "Family", sortOrder: 1)
        context.insert(church)
        context.insert(family)
        // Church's topics have all waited longer, but Family still gets its turns.
        let churchTopics = (0..<6).map { topic("Church \($0)", prayedDaysAgo: 20 - $0, in: context, list: church, position: $0) }
        let familyTopics = (0..<2).map { topic("Family \($0)", prayedDaysAgo: 5 - $0, in: context, list: family, position: $0) }

        let titles = PrayerSessionBuilder.suggested(from: churchTopics + familyTopics, now: now, calendar: calendar).map(\.title)

        #expect(titles == ["Church 0", "Church 1", "Church 2", "Family 0", "Family 1"])
    }

    @Test func listSuggestionSettingsAreHonored() throws {
        let context = try makeContext()
        let daily = PrayerList(name: "Daily")
        daily.suggestion = .everyDay
        let chosenOnly = PrayerList(name: "Chosen")
        chosenOnly.suggestion = .whenChosen
        context.insert(daily)
        context.insert(chosenOnly)
        let dailyTopics = (0..<6).map { topic("Daily \($0)", prayedDaysAgo: 1, in: context, list: daily) }
        let hidden = topic("Hidden", in: context, list: chosenOnly)
        let pinned = topic("Pinned", prayedDaysAgo: 1, in: context, list: chosenOnly)
        pinned.isPinned = true
        let other = topic("Other", prayedDaysAgo: 2, in: context)

        let titles = PrayerSessionBuilder.suggested(from: dailyTopics + [hidden, pinned, other], now: now, calendar: calendar).map(\.title)

        #expect(titles.contains("Pinned"))
        #expect(dailyTopics.allSatisfy { titles.contains($0.title) })
        #expect(titles.contains("Other"))
        #expect(!titles.contains("Hidden"))
    }

    @Test func archivedTopicsLeaveSessionsAndComeBackWhenUnarchived() throws {
        let context = try makeContext()
        let archived = topic("Archived", in: context)
        archived.isPinned = true
        archived.archive(at: now)
        let open = topic("Open", in: context)

        #expect(!archived.isPinned)
        #expect(PrayerSessionBuilder.suggested(from: [archived, open], now: now, calendar: calendar).map(\.title) == ["Open"])

        archived.unarchive()
        #expect(PrayerSessionBuilder.suggested(from: [archived, open], now: now, calendar: calendar).count == 2)

        archived.archive(at: now)
        archived.markAnswered(at: now)
        #expect(!archived.isArchived)
    }

    @Test func selectionRoundTripsThroughCoding() throws {
        var selection = PrayThroughSelection(mode: .topics)
        selection.topicIDs = ["a", "b"]
        let data = try JSONEncoder().encode(selection)
        #expect(try JSONDecoder().decode(PrayThroughSelection.self, from: data) == selection)
    }

    @Test func skipTodayLeavesATopicOutUntilTomorrow() throws {
        let context = try makeContext()
        let skipped = topic("Skipped", in: context)
        skipped.isPinned = true
        let open = topic("Open", in: context)
        skipped.skipToday(now: now, calendar: calendar)

        #expect(PrayerSessionBuilder.suggested(from: [skipped, open], now: now, calendar: calendar).map(\.title) == ["Open"])

        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
        #expect(!skipped.isSkipped(at: tomorrow))
        #expect(PrayerSessionBuilder.suggested(from: [skipped, open], now: tomorrow, calendar: calendar).contains { $0.title == "Skipped" })
    }

    @Test func deletingAListKeepsItsAnsweredAndArchivedTopics() throws {
        let context = try makeContext()
        let family = PrayerList(name: "Family")
        context.insert(family)
        let active = topic("Active", in: context, list: family)
        let answered = topic("Answered", in: context, list: family)
        answered.markAnswered(at: now)
        let archived = topic("Archived", in: context, list: family)
        archived.archive(at: now)
        try context.save()
        _ = active

        PrayerListDeletion.delete(family, in: context)
        try context.save()

        let remaining = try context.fetch(FetchDescriptor<PrayerTopic>())
        #expect(Set(remaining.map(\.title)) == ["Answered", "Archived"])
        #expect(remaining.allSatisfy { $0.list == nil })
        #expect(try context.fetchCount(FetchDescriptor<PrayerList>()) == 0)
    }

    @Test func monthSummaryCountsPrayedTimesAndAnswers() throws {
        let context = try makeContext()
        let lastMonth = calendar.date(byAdding: .month, value: -1, to: now)!
        let mom = topic("Mom", in: context)
        mom.markPrayed(at: lastMonth)
        mom.markPrayed(at: now)
        mom.markPrayed(at: now)
        let job = topic("Job", in: context)
        job.markPrayed(at: now)
        job.markAnswered(at: now)
        let old = topic("Old", in: context)
        old.markAnswered(at: lastMonth)

        let summary = PrayerTopicMonthSummary.make(from: [mom, job, old], now: now, calendar: calendar)

        #expect(summary.prayedTimes == 3)
        #expect(summary.answered == 1)
        #expect(mom.prayedCount == 3)
    }

    @Test func prayedHistoryKeepsOnlyTheMostRecentTimes() throws {
        let context = try makeContext()
        let mom = topic("Mom", in: context)
        for day in 0..<(PrayerTopic.prayedHistoryLimit + 5) {
            mom.markPrayed(at: now.addingTimeInterval(TimeInterval(day)))
        }
        #expect(mom.prayedDates.count == PrayerTopic.prayedHistoryLimit)
        #expect(mom.prayedCount == PrayerTopic.prayedHistoryLimit + 5)
    }
}

/// Serialized because the deletion tests set the shared `statsClearedAt`.
@MainActor
@Suite(.serialized)
struct PrayerSessionClockTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func clock() -> (PrayerSessionClock, () -> [(Date, Date)], () -> [Int]) {
        let clock = PrayerSessionClock()
        var recorded: [(Date, Date)] = []
        var sessions: [Int] = []
        clock.recordStretch = { recorded.append(($0, $1)) }
        clock.beginMindful = { _ in }
        clock.endMindful = { _ in }
        clock.recordSession = { sessions.append($0) }
        return (clock, { recorded }, { sessions })
    }

    @Test func countsTimeBetweenResumeAndFinish() {
        let (clock, stretches, sessions) = clock()
        clock.resume(at: start)
        clock.noteActivity(at: start.addingTimeInterval(120))
        clock.finish(at: start.addingTimeInterval(300), recordsSession: true)

        #expect(clock.countedSeconds == 300)
        #expect(stretches().count == 1)
        #expect(sessions() == [300])
    }

    @Test func stopsCountingAfterTheIdleLimit() {
        let (clock, _, _) = clock()
        clock.resume(at: start)
        clock.finish(at: start.addingTimeInterval(3 * 60 * 60), recordsSession: false)

        #expect(clock.countedSeconds == Int(PrayerSessionClock.idleLimit))
    }

    @Test func activityAfterIdlingStartsANewStretch() {
        let (clock, stretches, _) = clock()
        clock.resume(at: start)
        let back = start.addingTimeInterval(PrayerSessionClock.idleLimit + 600)
        clock.noteActivity(at: back)
        clock.finish(at: back.addingTimeInterval(60), recordsSession: false)

        #expect(stretches().count == 2)
        #expect(clock.countedSeconds == Int(PrayerSessionClock.idleLimit) + 60)
    }

    @Test func pausedTimeIsNotCounted() {
        let (clock, _, sessions) = clock()
        clock.resume(at: start)
        clock.pause(at: start.addingTimeInterval(60))
        clock.resume(at: start.addingTimeInterval(600))
        clock.finish(at: start.addingTimeInterval(660), recordsSession: false)

        #expect(clock.countedSeconds == 120)
        #expect(sessions().isEmpty)
    }

    @Test func timeBeforeAStatsDeletionIsNotRecordedAgain() {
        defer { PrayerSessionClock.statsClearedAt = .distantPast }
        let (clock, stretches, sessions) = clock()
        clock.resume(at: start)
        PrayerSessionClock.statsClearedAt = start.addingTimeInterval(200)
        clock.finish(at: start.addingTimeInterval(300), recordsSession: true)

        #expect(stretches().map(\.0) == [start.addingTimeInterval(200)])
        #expect(clock.countedSeconds == 100)
        #expect(sessions() == [100])
    }

    @Test func aStatsDeletionStartsTheSessionTotalOver() {
        defer { PrayerSessionClock.statsClearedAt = .distantPast }
        let (clock, _, sessions) = clock()
        clock.resume(at: start)
        clock.pause(at: start.addingTimeInterval(60))
        PrayerSessionClock.statsClearedAt = start.addingTimeInterval(120)
        clock.resume(at: start.addingTimeInterval(600))
        clock.finish(at: start.addingTimeInterval(660), recordsSession: true)

        #expect(clock.countedSeconds == 60)
        #expect(sessions() == [60])
    }

    @Test func healthKeepsTheWholeStretchAfterADeletion() {
        defer { PrayerSessionClock.statsClearedAt = .distantPast }
        let (clock, _, _) = clock()
        var mindfulEnds: [Date] = []
        clock.endMindful = { mindfulEnds.append($0) }
        clock.resume(at: start)
        PrayerSessionClock.statsClearedAt = start.addingTimeInterval(200)
        clock.finish(at: start.addingTimeInterval(300), recordsSession: false)

        #expect(mindfulEnds == [start.addingTimeInterval(300)])
    }
}

struct PrayerScriptureCatalogTests {
    private let catalog = PrayerScriptureCatalog.load(bundle: .main)

    @Test func everyCategoryHasVersesAndAPrompt() {
        for category in PrayerCategory.allCases {
            let entry = catalog.entry(for: category)
            #expect(entry != nil, "Missing \(category.rawValue)")
            #expect(!(entry?.verses.isEmpty ?? true), "No verses for \(category.rawValue)")
            #expect(!(entry?.prompt.isEmpty ?? true), "No prompt for \(category.rawValue)")
        }
        #expect(!catalog.welcome.isEmpty)
        #expect(!catalog.closing.isEmpty)
    }

    @Test func aPrayerTimerVerseIsAnOpeningVerseAndNotTheLastOneAgain() {
        let openings = Set(catalog.welcome.map(\.reference))
        var generator = SeededGenerator(seed: 7)
        var previous: String?
        for _ in 0..<50 {
            let reference = catalog.timerVerseReference(excluding: previous, using: &generator)
            #expect(reference.map(openings.contains) == true)
            #expect(reference != previous)
            previous = reference
        }

        // With a single verse, it's shown again rather than nothing.
        let single = PrayerScriptureCatalog(
            welcome: [.init(line: "", reference: "James 5:16")],
            closing: [],
            categories: []
        )
        #expect(single.timerVerseReference(excluding: "James 5:16", using: &generator) == "James 5:16")
    }

    @Test func keywordsInferTheCategory() {
        #expect(catalog.inferredCategory(for: "Mom's surgery on Tuesday") == .health)
        #expect(catalog.inferredCategory(for: "Jake's job interview") == .provision)
        #expect(catalog.inferredCategory(for: "Safe travel for the Smiths") == .protection)
        #expect(catalog.inferredCategory(for: "Reconcile with my friend Sam") == .love)
        #expect(catalog.inferredCategory(for: "Weary and discouraged at work") == .strength)
        #expect(catalog.inferredCategory(for: "Our country's election") == .nation)
        // A word shared with Church goes to Church, which comes first in the catalog.
        #expect(catalog.inferredCategory(for: "Missionaries around the world") == .church)
        #expect(catalog.inferredCategory(for: "Something unrelated") == nil)
    }

    @Test func generalTopicsUseTheirInferredCategory() {
        #expect(catalog.effectiveCategory(category: .general, title: "Grief over Dad", notes: "") == .comfort)
        #expect(catalog.effectiveCategory(category: .family, title: "Surgery", notes: "") == .family)
    }

    private func request(
        _ id: String,
        _ category: PrayerCategory,
        attached: [String] = [],
        prayedCount: Int = 0
    ) -> PrayerScriptureCatalog.VerseRequest {
        .init(id: id, attached: attached, category: category, prayedCount: prayedCount)
    }

    @Test func notesSplitIntoPointsGroupedByBlankLines() {
        let notes = "  Spiritual wellness\nSafety at school \n\n\nLine 8\n   \nLine 9\n"
        #expect(PrayerNotePoints.groups(from: notes) == [["Spiritual wellness", "Safety at school"], ["Line 8"], ["Line 9"]])
        #expect(PrayerNotePoints.groups(from: " \n\n").isEmpty)
    }

    @Test func everyCategoryHasAtLeastTwelveDistinctVerses() {
        for entry in catalog.categories {
            #expect(entry.verses.count >= 12, "Only \(entry.verses.count) verses for \(entry.id)")
            #expect(Set(entry.verses).count == entry.verses.count, "Repeated verse in \(entry.id)")
        }
    }

    @Test func attachedVersesComeFirstAndRotate() {
        let attached = ["John 3:16", "Romans 8:28"]
        let first = catalog.dealVerses([request("a", .health, attached: attached, prayedCount: 0)], day: 100)
        let later = catalog.dealVerses([request("a", .health, attached: attached, prayedCount: 3)], day: 100)
        #expect(first["a"] == "John 3:16")
        #expect(later["a"] == "Romans 8:28")
    }

    @Test func topicsInOneCategoryGetDifferentVersesInASession() {
        let requests = (0..<12).map { request("family-\($0)", .family) }
        let dealt = catalog.dealVerses(requests, day: 12_345)
        #expect(dealt.count == 12)
        #expect(Set(dealt.values).count == 12)
        #expect(dealt.values.allSatisfy { catalog.entry(for: .family)?.verses.contains($0) == true })
    }

    @Test func dealingSkipsVersesAlreadyOnScreen() {
        let verses = catalog.entry(for: .peace)?.verses ?? []
        let taken = Set(verses.dropLast())
        let dealt = catalog.dealVerses([request("a", .peace)], day: 7, taken: taken)
        #expect(dealt["a"] == verses.last)
    }

    @Test func aCategoryThatRunsOutWrapsAround() {
        let count = catalog.entry(for: .church)?.verses.count ?? 0
        let requests = (0..<(count + 2)).map { request("church-\($0)", .church) }
        let dealt = catalog.dealVerses(requests, day: 3)
        #expect(dealt.count == count + 2)
        #expect(Set(dealt.values).count == count)
    }

    @Test func theDealIsRepeatableAndChangesByDay() {
        let requests = [request("a", .health), request("b", .health)]
        #expect(catalog.dealVerses(requests, day: 500) == catalog.dealVerses(requests, day: 500))
        #expect(catalog.dealVerses(requests, day: 500)["a"] != catalog.dealVerses(requests, day: 501)["a"])
    }

    @Test func aDailyTopicSeesEveryVerseBeforeOneRepeats() {
        let count = catalog.entry(for: .guidance)?.verses.count ?? 0
        // The first day of a cycle of `count` days.
        let firstDay = count * 40
        let seen = (firstDay..<(firstDay + count)).compactMap { day in
            catalog.dealVerses([request("a", .guidance)], day: day)["a"]
        }
        #expect(Set(seen).count == count)
    }

    @MainActor
    @Test func everyCatalogReferenceResolvesInTheBible() async {
        let books = await BibleRepository.shared.loadAllBooks()
        let references = catalog.categories.flatMap(\.verses) + catalog.closing + catalog.welcome.map(\.reference)
        for reference in references {
            #expect(PrayerPassageText.passage(for: reference, in: books) != nil, "Unresolved: \(reference)")
        }
    }
}

struct PrayerPageSnapperTests {
    /// A screen 800 points tall: a welcome page, a normal topic, a long topic (2,000), a closing.
    private let screen: CGFloat = 800
    private var pages: [PrayerPageSnapper.Page] {
        PrayerPageSnapper.pages(heights: [800, 800, 2_000, 800])
    }

    private func target(from start: CGFloat, to proposed: CGFloat) -> CGFloat {
        PrayerPageSnapper.target(start: start, proposed: proposed, pages: pages, containerHeight: screen)
    }

    @Test func aSwipeMovesOnePageEvenWhenFlickedHard() {
        #expect(target(from: 0, to: 300) == 800)
        #expect(target(from: 0, to: 3_000) == 800)
    }

    @Test func aShortDragSettlesBack() {
        #expect(target(from: 800, to: 840) == 800)
        #expect(target(from: 800, to: 760) == 800)
    }

    @Test func aLongPageScrollsFreelyUntilItsBottomEdge() {
        // The long page spans 1,600–3,600; it fills the screen from 1,600 to 2,800.
        #expect(target(from: 1_600, to: 2_000) == 2_000)
        #expect(target(from: 2_000, to: 9_000) == 2_800)
        // Only once at its bottom edge does the next swipe reach the closing page.
        #expect(target(from: 2_800, to: 3_100) == 3_600)
    }

    @Test func goingBackScrollsALongPageUpToItsTopThenToTheEarlierPage() {
        #expect(target(from: 2_400, to: 0) == 1_600)
        #expect(target(from: 1_600, to: 1_000) == 800)
    }

    @Test func goingBackIntoALongPageArrivesAtItsEnd() {
        #expect(target(from: 3_600, to: 3_300) == 2_800)
    }

    @Test func theFirstAndLastPagesStayPut() {
        #expect(target(from: 0, to: -400) == 0)
        #expect(target(from: 3_600, to: 4_400) == 3_600)
    }
}

struct PrayerTimerModeTests {
    @Test func guidedIsOfferedOnlyWithTopics() {
        #expect(PrayerTimerMode.available(offersGuided: false) == [.prayer])
        #expect(PrayerTimerMode.available(offersGuided: true) == [.guided, .prayer])
    }

    @Test func savedSettingsResolveToTheCardsMode() {
        #expect(PrayerTimerMode.resolve(guidedEnabled: true, offersGuided: true) == .guided)
        #expect(PrayerTimerMode.resolve(guidedEnabled: false, offersGuided: true) == .prayer)
        // Without topics, a guided choice shows as plain prayer.
        #expect(PrayerTimerMode.resolve(guidedEnabled: true, offersGuided: false) == .prayer)
    }

    @Test func eachModeImpliesItsGuidedSetting() {
        #expect(PrayerTimerMode.guided.guidedSetting == true)
        #expect(PrayerTimerMode.prayer.guidedSetting == false)
    }

    @Test func studyTimerStatsShowOnlyForPeopleWhoUsedIt() {
        // The study timer was retired; its past time stays viewable.
        #expect(PrayerStatsCardSource.offered(hasStudyTimerHistory: false) == [.prayer, .studyBible])
        #expect(PrayerStatsCardSource.offered(hasStudyTimerHistory: true) == [.prayer, .study, .studyBible])
    }
}

struct PrayerTimeOfDayTests {
    private let calendar = Calendar(identifier: .gregorian)

    private func date(hour: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: 28, hour: hour, minute: 30))!
    }

    @MainActor
    @Test func hoursMapToTheirLight() {
        #expect(PrayerTimeOfDay.at(date(hour: 4), calendar: calendar) == .night)
        #expect(PrayerTimeOfDay.at(date(hour: 5), calendar: calendar) == .dawn)
        #expect(PrayerTimeOfDay.at(date(hour: 7), calendar: calendar) == .dawn)
        #expect(PrayerTimeOfDay.at(date(hour: 8), calendar: calendar) == .day)
        #expect(PrayerTimeOfDay.at(date(hour: 16), calendar: calendar) == .day)
        #expect(PrayerTimeOfDay.at(date(hour: 17), calendar: calendar) == .dusk)
        #expect(PrayerTimeOfDay.at(date(hour: 19), calendar: calendar) == .dusk)
        #expect(PrayerTimeOfDay.at(date(hour: 20), calendar: calendar) == .night)
    }

    @MainActor
    @Test func oneSceneShowsAllDayAndTheNextDayMovesOn() {
        func at(day: Int, hour: Int) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour))!
        }
        let today = PrayerScene.forDay(of: at(day: 28, hour: 6), calendar: calendar)
        // Dawn, day, dusk, and night all share it, including after midnight.
        for hour in [5, 12, 18, 23] {
            #expect(PrayerScene.forDay(of: at(day: 28, hour: hour), calendar: calendar) == today)
        }
        #expect(PrayerScene.forDay(of: at(day: 29, hour: 2), calendar: calendar) == today)

        // Each following day brings the next scene, and all three come around in turn.
        let days = (28...30).map { PrayerScene.forDay(of: at(day: $0, hour: 9), calendar: calendar) }
        #expect(Set(days).count == PrayerScene.allCases.count)
        #expect(PrayerScene.forDay(of: at(day: 31, hour: 9), calendar: calendar) == today)
    }

    @Test func welcomeVerseStaysAllDayAndRotatesDaily() {
        let catalog = PrayerScriptureCatalog.load(bundle: .main)
        #expect(catalog.welcome.count == 14)
        let start = calendar.date(from: DateComponents(year: 2026, month: 11, day: 1))!

        // Every hour of one day gets the same verse.
        let hours = (0..<24).compactMap { hour in
            catalog.welcome(on: calendar.date(byAdding: .hour, value: hour, to: start)!, calendar: calendar)
        }
        #expect(Set(hours).count == 1)

        // Fourteen days in a row show all fourteen.
        let days = (0..<14).compactMap { offset in
            catalog.welcome(on: calendar.date(byAdding: .day, value: offset, to: start)!, calendar: calendar)
        }
        #expect(Set(days).count == 14)
    }
}
