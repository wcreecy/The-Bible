import Foundation
import Testing
@testable import Bible

@MainActor
struct SpacedReviewTests {
    private let mode = MissedGameQuestionStore.ReviewMode(game: .bibleQuiz)
    private let start = Date()

    private func day(_ days: Int, after date: Date) -> Date {
        Calendar.current.date(byAdding: .day, value: days, to: date) ?? date
    }

    private func record(_ store: MissedGameQuestionStore, id: String = "q1", at date: Date) {
        store.record(game: .bibleQuiz, bookNames: ["John"], topic: "Test", questionID: id, date: date)
    }

    @Test func oneMissBecomesDueTomorrowAndRetiresAfterFourSpacedSuccesses() throws {
        let store = MissedGameQuestionStore(entries: [])
        record(store, at: start)
        #expect(!store.isReviewReady(mode, now: start))
        var due = day(1, after: start)
        for (index, interval) in [3, 7, 21].enumerated() {
            #expect(store.dueCount(for: mode, now: due.addingTimeInterval(-1)) == 0)
            #expect(store.isReviewReady(mode, now: due))
            #expect(store.questionIDsForReview(mode, now: due) == ["q1"])
            store.resolveReviewQuestion(game: .bibleQuiz, questionID: "q1", date: due)
            let entry = try #require(store.cloudPayload().entries.first)
            #expect(entry.successfulReviews == index + 1)
            #expect(entry.dueDate == day(interval, after: due))
            // A duplicate callback cannot advance the schedule again.
            store.resolveReviewQuestion(game: .bibleQuiz, questionID: "q1", date: due)
            #expect(store.cloudPayload().entries.first?.successfulReviews == index + 1)
            due = day(interval, after: due)
        }
        store.resolveReviewQuestion(game: .bibleQuiz, questionID: "q1", date: due)
        #expect(!store.containsMiss(game: .bibleQuiz, questionID: "q1"))
        #expect(store.cloudPayload().tombstones.count == 1)
    }

    @Test func reviewingAnOlderQuestionKeepsItInTheBoundedCloudPayload() {
        let store = MissedGameQuestionStore(entries: [])
        record(store, id: "older", at: day(-3, after: start))
        for index in 0..<310 {
            record(store, id: "q\(index)", at: day(-2, after: start).addingTimeInterval(Double(index)))
        }
        #expect(!store.cloudPayload().entries.contains { $0.questionID == "older" })
        store.resolveReviewQuestion(game: .bibleQuiz, questionID: "older", date: start)
        #expect(store.cloudPayload().entries.contains { $0.questionID == "older" && $0.successfulReviews == 1 })
    }

    @Test func anotherMissRestartsTheSequence() throws {
        let store = MissedGameQuestionStore(entries: [])
        record(store, at: start)
        let firstReview = day(1, after: start)
        store.resolveReviewQuestion(game: .bibleQuiz, questionID: "q1", date: firstReview)
        let missedAgain = day(3, after: firstReview)
        record(store, at: missedAgain)
        let entry = try #require(store.cloudPayload().entries.first)
        #expect(entry.successfulReviews == 0)
        #expect(entry.dueDate == day(1, after: missedAgain))
    }

    @Test func sessionsTakeTheOldestDueQuestionsAndNeverMoreThanTen() {
        let store = MissedGameQuestionStore(entries: [])
        for index in 0..<12 {
            record(store, id: "q\(index)", at: start.addingTimeInterval(Double(index)))
        }
        record(store, id: "future", at: day(10, after: start))
        let ids = store.questionIDsForReview(mode, count: 100, now: day(2, after: start))
        #expect(ids == (0..<10).map { "q\($0)" })
        #expect(store.questionIDsForReview(mode, count: 0, now: day(2, after: start)).isEmpty)
    }

    @Test func historiesWithoutSchedulingFieldsDecodeAndAreReady() throws {
        let json = """
        {"id":"\(UUID().uuidString)","game":"bibleQuiz","bookNames":["John"],
         "topic":"Test","questionID":"q1","date":\(start.timeIntervalSinceReferenceDate)}
        """
        let entry = try JSONDecoder().decode(MissedGameQuestionStore.Entry.self, from: Data(json.utf8))
        let store = MissedGameQuestionStore(entries: [entry])
        #expect(store.isReviewReady(mode, now: start))
        #expect(ReviewRoundProgress.all(store: store).first { $0.game == .quiz }?.isReady == true)
    }

    @Test func progressSurvivesRoundTripAndStaleCloudCopies() throws {
        let phone = MissedGameQuestionStore(entries: [])
        record(phone, at: start)
        let stale = phone.cloudPayload()
        let due = day(1, after: start)
        phone.resolveReviewQuestion(game: .bibleQuiz, questionID: "q1", date: due)
        let data = try JSONEncoder().encode(phone.cloudPayload())
        let payload = try JSONDecoder().decode(MissedGameQuestionStore.CloudPayload.self, from: data)
        let tablet = MissedGameQuestionStore(entries: [])
        tablet.merge(payload, now: due)
        tablet.merge(stale, now: due)
        phone.merge(tablet.cloudPayload(), now: due)
        #expect(Set(phone.cloudPayload().entries) == Set(tablet.cloudPayload().entries))
        #expect(tablet.dueCount(for: mode, now: due) == 0)
        #expect(tablet.cloudPayload().entries.first?.successfulReviews == 1)
    }

    @Test func latestMissWinsOverOfflineReviewAndBothDevicesConverge() {
        let phone = MissedGameQuestionStore(entries: [])
        record(phone, at: start)
        let tablet = MissedGameQuestionStore(entries: phone.cloudPayload().entries)
        let due = day(1, after: start)
        phone.resolveReviewQuestion(game: .bibleQuiz, questionID: "q1", date: due)
        record(tablet, at: due.addingTimeInterval(60))
        let phonePayload = phone.cloudPayload()
        phone.merge(tablet.cloudPayload(), now: due.addingTimeInterval(120))
        tablet.merge(phonePayload, now: due.addingTimeInterval(120))
        #expect(Set(phone.cloudPayload().entries) == Set(tablet.cloudPayload().entries))
        #expect(phone.cloudPayload().entries.first?.successfulReviews == 0)
    }

    @Test func retirementCannotBeUndoneByAStaleCopyButALaterMissReturns() throws {
        let phone = MissedGameQuestionStore(entries: [])
        record(phone, at: start)
        let stale = phone.cloudPayload()
        var due = day(1, after: start)
        for interval in [3, 7, 21] {
            phone.resolveReviewQuestion(game: .bibleQuiz, questionID: "q1", date: due)
            due = day(interval, after: due)
        }
        phone.resolveReviewQuestion(game: .bibleQuiz, questionID: "q1", date: due)
        phone.merge(stale, now: due)
        #expect(phone.reviewCount(for: mode) == 0)
        let tablet = MissedGameQuestionStore(entries: [])
        record(tablet, at: due.addingTimeInterval(60))
        phone.merge(tablet.cloudPayload(), now: due.addingTimeInterval(120))
        #expect(phone.reviewCount(for: mode) == 1)
    }
}
