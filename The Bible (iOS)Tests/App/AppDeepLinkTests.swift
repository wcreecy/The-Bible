import Foundation
import Testing
@testable import Bible

struct AppDeepLinkTests {
    @Test
    func homeLinkOpensHome() throws {
        let url = try #require(URL(string: "thebible://home"))
        #expect(AppDeepLink(url: url) == .home)
    }

    @Test
    func prayerLinkOpensGuidedPrayer() throws {
        let url = try #require(URL(string: "thebible://prayer"))
        #expect(AppDeepLink(url: url) == .guidedPrayer(.setup))
    }

    @Test
    func prayerLinksCarryWhatToStart() throws {
        let cases: [(String, GuidedPrayerLaunch)] = [
            ("thebible://prayer?start=guided", .guided(minutes: nil)),
            ("thebible://prayer?start=guided&minutes=5", .guided(minutes: 5)),
            ("thebible://prayer?start=timer&minutes=10", .timer(minutes: 10)),
            ("thebible://prayer?topic=ABC", .topic(id: "ABC")),
            // A timer needs a length; without one, setup lets the person choose.
            ("thebible://prayer?start=timer", .setup),
            ("thebible://prayer?start=guided&minutes=0", .guided(minutes: nil)),
            ("thebible://prayer?start=unknown", .setup)
        ]
        for (string, launch) in cases {
            let url = try #require(URL(string: string))
            #expect(AppDeepLink(url: url) == .guidedPrayer(launch), "\(string)")
        }
    }

    @Test
    func prayerLaunchURLsRoundTrip() {
        let launches: [GuidedPrayerLaunch] = [.setup, .guided(minutes: nil), .guided(minutes: 5), .timer(minutes: 10), .topic(id: "A B")]
        for launch in launches {
            #expect(AppDeepLink(url: launch.url) == .guidedPrayer(launch))
        }
    }

    @Test
    func openLinkCarriesTheVerse() throws {
        let url = try #require(URL(string: "thebible://open?book=John&chapter=3&verse=16"))
        #expect(AppDeepLink(url: url) == .open(book: "John", chapter: 3, verse: 16))
    }

    @Test
    func schemeHostAndParameterNamesIgnoreCase() throws {
        let url = try #require(URL(string: "TheBible://OPEN?Book=1%20John&CHAPTER=4&Verse=8"))
        #expect(AppDeepLink(url: url) == .open(book: "1 John", chapter: 4, verse: 8))
    }

    @Test
    func incompleteOrForeignLinksAreIgnored() throws {
        let rejected = [
            "thebible://open?book=John&chapter=3",
            "thebible://open?book=&chapter=3&verse=16",
            "thebible://open?book=John&chapter=three&verse=16",
            "thebible://ref?book=John&chapter=3&start=16",
            "https://open?book=John&chapter=3&verse=16"
        ]
        for string in rejected {
            let url = try #require(URL(string: string))
            #expect(AppDeepLink(url: url) == nil, "\(string)")
        }
    }
}
