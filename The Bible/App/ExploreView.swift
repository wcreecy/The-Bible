import AppIntents
import SwiftUI
import TipKit

/// More › Explore the App: every main feature in a sentence, with Try It to go straight there.
/// Tapping a feature opens its page: how to find it, its Home card, and its widget and Siri
/// phrase. Features this device has used get a checkmark.
struct ExploreView: View {
    @AppStorage(AppStorageKey.exploreTriedTopics) private var triedRaw = ""

    var body: some View {
        let tried = ExploreProgress.triedIDs(from: triedRaw)

        List {
            TipView(ExploreFeaturesTip())
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)

            Section {
                ExploreProgressRow(
                    tried: ExploreSection.allTopics.filter { tried.contains($0.storageID) }.count,
                    total: ExploreSection.allTopics.count
                )
            }
            .listRowBackground(HeroCardListRowBackground())

            ForEach(ExploreSection.allCases) { section in
                Section(section.title) {
                    ForEach(section.items) { item in
                        // The More tab's path holds only `MoreDestination`s, so the page is one.
                        NavigationLink(value: MoreDestination.exploreTopic(item.topic)) {
                            ExploreRow(item: item, isTried: tried.contains(item.topic.storageID))
                        }
                    }
                }
                .listRowBackground(HeroCardListRowBackground())
            }
        }
        .scrollContentBackground(.hidden)
        .tabBarContentClearance()
        .background(AppBackgroundView(tab: .more))
        .navigationTitle("Explore the App")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// One feature on the Explore page.
struct ExploreItem: Identifiable {
    let topic: ExploreTopic
    let title: LocalizedStringResource
    let detail: LocalizedStringResource
    let systemImage: String
    /// How to get there yourself, on iPhone and in narrow iPad windows. Text, so a step can
    /// show the symbol of the button to tap.
    let path: Text
    /// The route on a full-width iPad, where it differs.
    var regularPath: Text? = nil
    /// The Home card that shows this feature, which its page can show or hide.
    var homeCard: HomeCardID? = nil
    /// Says how `homeCard` relates to this feature when its name doesn't, in place of
    /// "<card> card" under Show on Home.
    var homeCardDetail: LocalizedStringResource? = nil
    /// Whether Try It first offers to add `homeCard`, for a feature that lives on Home.
    var asksToAddHomeCard = false
    /// The widget or control for this feature, in a sentence.
    var widget: LocalizedStringResource? = nil
    /// A phrase from `BibleAppShortcuts` that opens this feature. `AppFeatureTests` checks
    /// that the shortcut still has it.
    var siriPhrase: LocalizedStringResource? = nil
    /// The feature's color on its page, matching its Home card where it has one.
    var tint: Color = .accentColor
    /// How to get there, one tap at a time, on iPhone and in narrow iPad windows. Pages
    /// without steps show `path` instead.
    var steps: [ExploreStep] = []
    /// The steps on a full-width iPad, where they differ.
    var regularSteps: [ExploreStep]? = nil
    /// The closer look in Feature in Detail, at the bottom of the page. Only features with
    /// more to them than their summary has room for have one.
    var details: [ExploreDetailSection] = []

    var id: ExploreTopic { topic }

    /// The color for small text and symbols on light backgrounds. Yellow and cyan are too
    /// pale to read there, so they deepen, to gold and to a darker cyan.
    var accent: Color {
        switch tint {
        case .yellow: Color(red: 0.72, green: 0.5, blue: 0)
        case .cyan: Color(red: 0, green: 0.5, blue: 0.66)
        default: tint
        }
    }

    /// Text on a filled button of `tint`: dark on yellow and cyan, which white can't be read on.
    var onTint: Color {
        tint == .yellow || tint == .cyan ? .black : .white
    }

    /// The feature Try It opens; nil for topics that aren't features, such as Siri & Shortcuts.
    var feature: AppFeature? {
        if case .feature(let feature) = topic { feature } else { nil }
    }
}

/// One step on the way to a feature: where to tap, with the symbol it shows if it has one.
struct ExploreStep {
    let title: LocalizedStringResource
    var systemImage: String? = nil
}

/// A group in a feature's Feature in Detail, such as "What You Can Search For".
struct ExploreDetailSection {
    let title: LocalizedStringResource
    let rows: [ExploreDetailRow]
}

/// One thing a feature does, explained, with things to try where they show it best.
struct ExploreDetailRow {
    let systemImage: String
    let title: LocalizedStringResource
    let detail: LocalizedStringResource
    var examples: [ExploreExample] = []
}

/// Something to try from a feature's page: a search to run, or a study page to open.
/// `ExploreDetailTests` checks that each one still shows what its row promises.
struct ExploreExample: Hashable {
    enum Action: Hashable {
        /// Searches for `title`, which shows off this kind of search.
        case search(BibleSearchKind)
        case study(AppRouter.StudyDestination)
    }

    let title: String
    let action: Action

    /// A kind of search's examples, as searches to try.
    static func searches(_ kind: BibleSearchKind) -> [ExploreExample] {
        kind.examples.map { ExploreExample(title: $0, action: .search(kind)) }
    }

    static func study(_ title: String, _ destination: AppRouter.StudyDestination) -> ExploreExample {
        ExploreExample(title: title, action: .study(destination))
    }
}

enum ExploreSection: String, CaseIterable, Identifiable {
    case read, study, keep, pray, more, beyond

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .read: "Read"
        case .study: "Study"
        case .keep: "Keep What You Find"
        case .pray: "Pray"
        case .more: "Play & Grow"
        case .beyond: "Beyond the App"
        }
    }

    /// Every topic on Explore, in order.
    static var allTopics: [ExploreTopic] {
        allCases.flatMap(\.items).map(\.topic)
    }

    /// A phrase for each shortcut in `BibleAppShortcuts`, in its order, shown on Siri &
    /// Shortcuts' page: usually the first, or a shorter one. `AppFeatureTests` checks them
    /// against the compiled shortcuts.
    static let siriPhrases: [LocalizedStringResource] = [
        "Pray with The Bible",
        "Continue reading in The Bible",
        "Today's verse in The Bible",
        "Open my prayer list in The Bible",
        "Open my reading plan in The Bible",
        "Read verse by verse in The Bible",
        "Search in The Bible",
        "Play a game in The Bible"
    ]

    static func item(for topic: ExploreTopic) -> ExploreItem? {
        allCases.lazy.flatMap(\.items).first { $0.topic == topic }
    }

    var items: [ExploreItem] {
        switch self {
        case .read:
            [
                ExploreItem(
                    topic: .feature(.verseOfDay),
                    title: "Verse of the Day",
                    detail: "A new verse each day on Home, and on a widget or in a notification if you like.",
                    systemImage: "sun.max",
                    path: Text("Home › Verse of the Day"),
                    homeCard: .verseOfDay,
                    asksToAddHomeCard: true,
                    widget: "The Verse of the Day widget puts each day's verse on your Home Screen.",
                    siriPhrase: "Today's verse in The Bible",
                    tint: .orange,
                    steps: [
                        ExploreStep(title: "Home", systemImage: "house"),
                        ExploreStep(title: "The Verse of the Day card", systemImage: "sun.max")
                    ]
                ),
                ExploreItem(
                    topic: .feature(.continueReading),
                    title: "Continue Reading",
                    detail: "Pick up where you left off, or at your bookmark, from Home, a widget, or Siri.",
                    systemImage: "bookmark",
                    path: Text("Home › Continue Reading"),
                    homeCard: .resumeReading,
                    widget: "The Continue Reading widget opens the chapter you were reading.",
                    siriPhrase: "Continue reading in The Bible",
                    tint: .blue,
                    steps: [
                        ExploreStep(title: "Home", systemImage: "house"),
                        ExploreStep(title: "The Continue Reading card", systemImage: "bookmark.fill")
                    ]
                ),
                ExploreItem(
                    topic: .verseActions,
                    title: "Verse Actions",
                    detail: "Highlight, favorite, bookmark, share, or study a verse from the row that opens under it.",
                    systemImage: "hand.tap",
                    path: Text("Bible › open a chapter › touch and hold a verse"),
                    tint: .mint,
                    steps: [
                        ExploreStep(title: "Bible", systemImage: "book"),
                        ExploreStep(title: "Open a chapter", systemImage: "book.pages"),
                        ExploreStep(title: "Touch and hold a verse, or tap it twice", systemImage: "hand.tap")
                    ],
                    details: Self.verseActionsDetails
                ),
                ExploreItem(
                    topic: .feature(.verseByVerse),
                    title: "Verse by Verse",
                    detail: "Read one verse at a time, with nothing else on screen.",
                    systemImage: "arrow.up.left.and.arrow.down.right",
                    path: Text("Bible › open a chapter › \(Image(systemName: "ellipsis.circle")) › Read Verse by Verse"),
                    regularPath: Text("Bible › open a chapter › \(Image(systemName: "arrow.up.left.and.arrow.down.right")), top right"),
                    siriPhrase: "Read verse by verse in The Bible",
                    tint: .brown,
                    steps: [
                        ExploreStep(title: "Bible", systemImage: "book"),
                        ExploreStep(title: "Open a chapter", systemImage: "book.pages"),
                        ExploreStep(title: "Reader Options", systemImage: "ellipsis.circle"),
                        ExploreStep(title: "Read Verse by Verse", systemImage: "arrow.up.left.and.arrow.down.right")
                    ],
                    regularSteps: [
                        ExploreStep(title: "Bible", systemImage: "book"),
                        ExploreStep(title: "Open a chapter", systemImage: "book.pages"),
                        ExploreStep(title: "The Verse by Verse button, top right", systemImage: "arrow.up.left.and.arrow.down.right")
                    ]
                ),
                ExploreItem(
                    topic: .feature(.readingPlans),
                    title: "Reading Plans",
                    detail: "Follow a plan through a book or the whole Bible, or build your own.",
                    systemImage: "calendar.badge.checkmark",
                    path: Text("Bible › Reading Plans"),
                    homeCard: .readingPlan,
                    widget: "The Reading Plan widget shows today's reading and your progress.",
                    siriPhrase: "Open my reading plan in The Bible",
                    tint: .blue,
                    steps: [
                        ExploreStep(title: "Bible", systemImage: "book"),
                        ExploreStep(title: "Reading Plans", systemImage: "calendar.badge.checkmark")
                    ]
                ),
                ExploreItem(
                    topic: .feature(.search),
                    title: "Search",
                    detail: "Find words, topics such as the Lord's Prayer, or references such as John 3:16.",
                    systemImage: "magnifyingglass",
                    path: Text("Bible › the magnifying glass at the top"),
                    siriPhrase: "Search in The Bible",
                    tint: .cyan,
                    steps: [
                        ExploreStep(title: "Bible", systemImage: "book"),
                        ExploreStep(title: "The magnifying glass at the top", systemImage: "magnifyingglass")
                    ],
                    details: Self.searchDetails
                )
            ]
        case .study:
            [
                ExploreItem(
                    topic: .feature(.study),
                    title: "Bible Study",
                    detail: "Book overviews, chapter insights, cross references, and the Hebrew and Greek words behind the text.",
                    systemImage: "text.book.closed",
                    path: Text("Bible › Bible Study"),
                    regularPath: Text("Bible › Bible Study, in the sidebar"),
                    homeCard: .study,
                    tint: .teal,
                    steps: [
                        ExploreStep(title: "Bible", systemImage: "book"),
                        ExploreStep(title: "Bible Study", systemImage: "text.book.closed")
                    ],
                    regularSteps: [
                        ExploreStep(title: "Bible", systemImage: "book"),
                        ExploreStep(title: "Bible Study, in the sidebar", systemImage: "text.book.closed")
                    ],
                    details: Self.studyDetails
                )
            ]
        case .keep:
            [
                ExploreItem(
                    topic: .feature(.notes),
                    title: "Notes",
                    detail: "Write notes with #tags. References such as John 3:16 become links to the verse. Your latest notes can show on Home.",
                    systemImage: "note.text",
                    path: Text("More › Notes"),
                    homeCard: .recentNotes,
                    tint: .yellow,
                    steps: [
                        ExploreStep(title: "More", systemImage: "ellipsis.circle"),
                        ExploreStep(title: "Notes", systemImage: "note.text")
                    ],
                    details: Self.notesDetails
                ),
                ExploreItem(
                    topic: .feature(.savedVerses),
                    title: "Saved Verses",
                    detail: "The verses you've favorited, with flashcards to help you memorize them.",
                    systemImage: "heart",
                    path: Text("More › Saved Verses"),
                    homeCard: .savedVerses,
                    widget: "The Pinned Verse widget keeps a verse in view, such as one you're memorizing. In the reader, touch and hold a verse, tap More, and choose Show on Widget.",
                    tint: .pink,
                    steps: [
                        ExploreStep(title: "More", systemImage: "ellipsis.circle"),
                        ExploreStep(title: "Saved Verses", systemImage: "heart")
                    ],
                    details: Self.savedVersesDetails
                ),
                ExploreItem(
                    topic: .flashcards,
                    title: "Flashcards",
                    detail: "Memorize your saved verses. Cards you know come back less often, and ones you miss come back the next day.",
                    systemImage: "rectangle.on.rectangle.angled",
                    path: Text("More › Saved Verses › Practice as Flashcards"),
                    tint: .purple,
                    steps: [
                        ExploreStep(title: "More", systemImage: "ellipsis.circle"),
                        ExploreStep(title: "Saved Verses", systemImage: "heart"),
                        ExploreStep(title: "Practice as Flashcards", systemImage: "rectangle.on.rectangle.angled")
                    ],
                    details: Self.flashcardsDetails
                ),
                ExploreItem(
                    topic: .backup,
                    title: "Back Up & Restore",
                    detail: "Save your notes, prayer lists, reading plans, and more to a file you keep, and bring them back anytime.",
                    systemImage: "externaldrive",
                    path: Text("More › Settings › Back Up & Restore"),
                    tint: .gray,
                    steps: [
                        ExploreStep(title: "More", systemImage: "ellipsis.circle"),
                        ExploreStep(title: "Settings", systemImage: "gear"),
                        ExploreStep(title: "Back Up & Restore", systemImage: "externaldrive")
                    ],
                    details: Self.backupDetails
                )
            ]
        case .pray:
            [
                ExploreItem(
                    topic: .feature(.prayerList),
                    title: "Prayer List",
                    detail: "Keep the people and needs you're praying for, and mark prayers answered.",
                    systemImage: "hands.sparkles",
                    path: Text("The Prayer tab"),
                    siriPhrase: "Open my prayer list in The Bible",
                    tint: .purple,
                    steps: [
                        ExploreStep(title: "The Prayer tab", systemImage: "hands.sparkles")
                    ],
                    details: Self.prayerListDetails
                ),
                ExploreItem(
                    topic: .feature(.guidedPrayer),
                    title: "Guided Prayer",
                    detail: "Pray through your list one topic at a time, each with a verse, with an optional timer. For a plain timer instead, tap Timer on Home's Prayer card.",
                    systemImage: "list.bullet.rectangle",
                    path: Text("Prayer › Prepare to Pray"),
                    homeCard: .timer,
                    widget: "The Guided Prayer widget, and the Start Prayer control on the Lock Screen and in Control Center, begin a prayer in one tap.",
                    siriPhrase: "Pray with The Bible",
                    // Indigo, like Prepare to Pray and Home's Prayer card.
                    tint: .indigo,
                    steps: [
                        ExploreStep(title: "The Prayer tab", systemImage: "hands.sparkles"),
                        ExploreStep(title: "Prepare to Pray, at the top", systemImage: "hands.sparkles.fill")
                    ]
                )
            ]
        case .more:
            [
                ExploreItem(
                    topic: .feature(.games),
                    title: "Games",
                    detail: "Trivia, word puzzles, crosswords, and more.",
                    systemImage: "gamecontroller",
                    path: Text("The Games tab"),
                    siriPhrase: "Play a game in The Bible",
                    tint: .green,
                    steps: [
                        ExploreStep(title: "The Games tab", systemImage: "gamecontroller")
                    ],
                    details: Self.gamesDetails
                ),
                ExploreItem(
                    topic: .feature(.stats),
                    title: "Stats",
                    detail: "The days you've read and prayed, the chapters and books you've read, and how your games are going.",
                    systemImage: "chart.bar",
                    path: Text("More › Stats"),
                    homeCard: .streaks,
                    homeCardDetail: "Your Progress card, which opens Stats",
                    tint: .orange,
                    steps: [
                        ExploreStep(title: "More", systemImage: "ellipsis.circle"),
                        ExploreStep(title: "Stats", systemImage: "chart.bar")
                    ]
                ),
                ExploreItem(
                    topic: .todaysIntention,
                    title: "Today's Focus",
                    detail: "Set one thing to focus on today. It shows on Home, and on your Lock Screen if Live Activities are on, then clears at midnight.",
                    systemImage: "target",
                    path: Text("Home › Today's Focus"),
                    homeCard: .dailyFocus,
                    tint: .purple,
                    steps: [
                        ExploreStep(title: "Home", systemImage: "house"),
                        ExploreStep(title: "Today's Focus card", systemImage: "target")
                    ]
                )
            ]
        case .beyond:
            [
                ExploreItem(
                    topic: .shortcuts,
                    title: "Siri & Shortcuts",
                    detail: "Ask Siri to open a prayer, your reading, or the verse of the day, or put one on the Action button.",
                    systemImage: "mic",
                    path: Text("Siri, Spotlight, the Shortcuts app, or the Action button"),
                    tint: .red
                )
            ]
        }
    }
}

// MARK: - Feature in Detail

// Each page's closer look. This text describes the app by hand, so update it when a feature
// changes. `ExploreDetailTests` checks that every example still shows what its row promises.
extension ExploreSection {
    // MARK: Search

    static let searchDetails: [ExploreDetailSection] = [searchKinds, narrowingSearch, otherWaysToSearch]

    /// Also the search screen's "What Can I Search For?" sheet.
    static let searchKinds = ExploreDetailSection(title: "What You Can Search For", rows: [
        ExploreDetailRow(
            systemImage: BibleSearchKind.reference.systemImage,
            title: BibleSearchKind.reference.title,
            detail: "Type a book and chapter, and a verse if you want one. Short names work too, such as Jn or 1 Cor. The passage comes first, ready to open.",
            examples: ExploreExample.searches(.reference)
        ),
        ExploreDetailRow(
            systemImage: BibleSearchKind.words.systemImage,
            title: BibleSearchKind.words.title,
            detail: "Finds verses with every word you type, in any order. The start of a word is enough: forgiv finds forgive, forgiven, and forgiveness.",
            examples: ExploreExample.searches(.words)
        ),
        ExploreDetailRow(
            systemImage: BibleSearchKind.topic.systemImage,
            title: BibleSearchKind.topic.title,
            detail: "Named stories and teachings appear above the verses. Tap one to read its passage.",
            examples: ExploreExample.searches(.topic)
        ),
        ExploreDetailRow(
            systemImage: BibleSearchKind.originalWord.systemImage,
            title: BibleSearchKind.originalWord.title,
            detail: "Finds every verse that uses a word from the original text: by its Strong's number, in Greek or Hebrew letters, or spelled in English letters.",
            examples: ExploreExample.searches(.originalWord)
        )
    ])

    /// Also the search screen's "What Can I Search For?" sheet.
    static let narrowingSearch = ExploreDetailSection(title: "Narrow It Down", rows: [
        ExploreDetailRow(
            systemImage: "line.3.horizontal.decrease",
            title: "One Testament or One Book",
            detail: "The choices under the search field search the whole Bible, the Old or New Testament, or a single book."
        ),
        ExploreDetailRow(
            systemImage: "clock.arrow.circlepath",
            title: "Recent Searches",
            detail: "Searches you open a verse from wait under the field, ready to run again. Clear them in Settings › Delete Data."
        )
    ])

    private static let otherWaysToSearch = ExploreDetailSection(title: "Other Ways In", rows: [
        ExploreDetailRow(
            systemImage: "house",
            title: "From Home",
            detail: "The search field at the top of Home shows matches as you type. Tap its magnifying glass for the full search."
        ),
        ExploreDetailRow(
            systemImage: "book",
            title: "While Reading",
            detail: "Tap the magnifying glass at the top of the reader."
        )
    ])

    // MARK: Verse Actions

    static let verseActionsDetails: [ExploreDetailSection] = [
        ExploreDetailSection(title: "Open and Close", rows: [
            ExploreDetailRow(
                systemImage: "hand.tap",
                title: "Under the Verse",
                detail: "Touch and hold a verse, or tap it once to select it and again to open its actions. Tap it a third time to close them."
            )
        ]),
        ExploreDetailSection(title: "The Row", rows: [
            ExploreDetailRow(
                systemImage: "highlighter",
                title: "Highlight",
                detail: "Tap a color above the row to highlight the verse. Tap the same color again to remove it."
            ),
            ExploreDetailRow(
                systemImage: "note.text",
                title: "Note, Favorite, and Bookmark",
                detail: "Note writes about the verse, Favorite adds it to Saved Verses, and Bookmark marks where you stopped. An icon is colored when the verse already has it."
            ),
            ExploreDetailRow(
                systemImage: "square.and.arrow.up",
                title: "Share",
                detail: "Send the verse as text or as an image, or copy it."
            )
        ]),
        ExploreDetailSection(title: "Share a Verse", rows: [
            ExploreDetailRow(
                systemImage: "text.quote",
                title: "As Text",
                detail: "Share Text sends the verse with its reference and translation. Share Text with App Link adds a link to The Bible on the App Store. Copy Text puts it on the clipboard."
            ),
            ExploreDetailRow(
                systemImage: "photo.on.rectangle.angled",
                title: "As an Image",
                detail: "Create Verse Image sets the verse on a gradient, a color, or one of your photos, in Square, Portrait, or Story size. Choose the font, alignment, and color, and drag the verse where you want it."
            ),
            ExploreDetailRow(
                systemImage: "pencil.tip.crop.circle",
                title: "Make It Your Own",
                detail: "Delete words to share only part of the verse, draw on the image with Markup, or, on devices that support it, tuck the verse behind the people or things in your photo."
            ),
            ExploreDetailRow(
                systemImage: "square.and.arrow.down",
                title: "Send or Save",
                detail: "Share sends the image, and Save Image keeps it in Photos. Include App Link adds the app's link beside it."
            )
        ]),
        ExploreDetailSection(title: "In More", rows: [
            ExploreDetailRow(
                systemImage: "hands.sparkles",
                title: "Pray This Verse",
                detail: "Turn the verse into a prayer of your own."
            ),
            ExploreDetailRow(
                systemImage: "character.book.closed",
                title: "Study",
                detail: "Compare translations, see the Hebrew or Greek words, and, where the verse has them, open your notes that mention it or its Scripture Connections."
            ),
            ExploreDetailRow(
                systemImage: "widget.small",
                title: "Show on Widget",
                detail: "Keep the verse on the Pinned Verse widget."
            )
        ]),
        ExploreDetailSection(title: "Elsewhere", rows: [
            ExploreDetailRow(
                systemImage: "arrow.up.left.and.arrow.down.right",
                title: "In Verse by Verse",
                detail: "Highlight, Favorite, Share, and a menu with the rest float under the verse."
            )
        ])
    ]

    // MARK: Bible Study

    static let studyDetails: [ExploreDetailSection] = [
        ExploreDetailSection(title: "What's in Bible Study", rows: [
            ExploreDetailRow(
                systemImage: "text.book.closed",
                title: "Book Overviews",
                detail: "For every book: who wrote it and why, when and where, the key people, how to read it, and how it builds on earlier books and looks ahead.",
                examples: [
                    .study("Genesis", .bookOverview(bookName: "Genesis")),
                    .study("John", .bookOverview(bookName: "John"))
                ]
            ),
            ExploreDetailRow(
                systemImage: "lightbulb",
                title: "Chapter Insights",
                detail: "For every chapter: a summary, where it fits in the story, the people and themes, the historical background, and related verses.",
                examples: [
                    .study("Psalm 23", .chapterInsights(bookName: "Psalms", chapterNumber: 23)),
                    .study("Romans 8", .chapterInsights(bookName: "Romans", chapterNumber: 8))
                ]
            ),
            ExploreDetailRow(
                systemImage: "arrow.triangle.branch",
                title: "Scripture Connections",
                detail: "Curated links between passages that shed light on each other. Save the ones you want to come back to."
            ),
            ExploreDetailRow(
                systemImage: "character.book.closed",
                title: "Word Study",
                detail: "The Hebrew or Greek word behind the English, with what it means and where else it's used. Search finds every verse with a word, too.",
                examples: [ExploreExample(title: "G3056", action: .search(.originalWord))]
            )
        ]),
        ExploreDetailSection(title: "From the Reader", rows: [
            ExploreDetailRow(
                systemImage: "hand.tap",
                title: "Study a Verse",
                detail: "Touch and hold a verse and tap More to compare translations, see its Hebrew or Greek words, or open Scripture Connections."
            ),
            ExploreDetailRow(
                systemImage: "lightbulb",
                title: "Study This Chapter",
                detail: "Chapter Insights is in the reader's \u{2026} menu, or behind the lightbulb at the top on a larger screen."
            )
        ])
    ]

    // MARK: Notes

    static let notesDetails: [ExploreDetailSection] = [
        ExploreDetailSection(title: "Kinds of Notes", rows: [
            ExploreDetailRow(
                systemImage: "note.text",
                title: "Your Own Notes",
                detail: "Anything you want to write down: a study, a reflection, a list. Tap + to start one."
            ),
            ExploreDetailRow(
                systemImage: "person.wave.2",
                title: "Sermon Notes",
                detail: "A note with the speaker, the church or location, and the date. Choose Sermon Note from +."
            ),
            ExploreDetailRow(
                systemImage: "hands.sparkles",
                title: "Prayer Notes",
                detail: "Anything you sensed, heard, or want to remember from prayer. In a guided prayer, choose New Prayer Note from ⋯ or after Amen."
            ),
            ExploreDetailRow(
                systemImage: "highlighter",
                title: "Verse Notes and Highlights",
                detail: "In the reader, touch and hold a verse, then tap a color to highlight it or Note to write about it. They're gathered here with the rest."
            )
        ]),
        ExploreDetailSection(title: "Tags and Links", rows: [
            ExploreDetailRow(
                systemImage: "number",
                title: "#Tags",
                detail: "Type # and a word anywhere in a note to tag it. Filter your notes by a tag, or rename and remove tags with Manage Tags."
            ),
            ExploreDetailRow(
                systemImage: "link",
                title: "Scripture Links",
                detail: "References such as John 3:16 become links. Tap one to preview the verse."
            ),
            ExploreDetailRow(
                systemImage: "text.magnifyingglass",
                title: "Notes Mentioning a Verse",
                detail: "In the reader, a verse's More menu lists the notes that mention it."
            )
        ]),
        ExploreDetailSection(title: "Take Them With You", rows: [
            ExploreDetailRow(
                systemImage: "square.and.arrow.up",
                title: "Share or Export",
                detail: "Share a single note, or choose Export All Notes from the \u{2026} menu for one Markdown file of them all."
            )
        ])
    ]

    // MARK: Prayer List

    static let prayerListDetails: [ExploreDetailSection] = [
        ExploreDetailSection(title: "Organize", rows: [
            ExploreDetailRow(
                systemImage: "list.bullet",
                title: "Lists",
                detail: "Group topics into lists such as Family, Church, or Personal. A list's \u{2026} menu renames, reorders, or shares it."
            ),
            ExploreDetailRow(
                systemImage: "text.badge.plus",
                title: "Add Several at Once",
                detail: "Add Several Topics takes a whole list, one topic per line, and shows a preview before anything is saved."
            )
        ]),
        ExploreDetailSection(title: "When to Pray", rows: [
            ExploreDetailRow(
                systemImage: PrayerFrequency.rotation.systemImage,
                title: "Automatic",
                detail: "A few topics come up each time you pray, so every topic gets its turn."
            ),
            ExploreDetailRow(
                systemImage: PrayerFrequency.everySession.systemImage,
                title: "Every Time or Next Time",
                detail: "Choose Every Time I Pray or Next Time I Pray. With Next Time, turn on Then Archive It to put the topic away afterward."
            ),
            ExploreDetailRow(
                systemImage: PrayerFrequency.onlyWhenTriggered.systemImage,
                title: "Only When I Choose It",
                detail: "Keep a topic out of the automatic picks. It still comes up on its days or date, with a reminder, or when you choose it."
            ),
            ExploreDetailRow(
                systemImage: "calendar",
                title: "Days and Dates",
                detail: "Have a topic come up on certain weekdays, once a month, or on a date, such as the day of a surgery."
            ),
            ExploreDetailRow(
                systemImage: "bell",
                title: "Prayer Reminders",
                detail: "Tap the bell on the Prayer tab to set times to pray, each with its own lists or topics, or just a timer. Tapping a reminder starts that prayer, and it never shows what you're praying for. To add a topic to one, open the topic's When to Pray and choose Remind Me to Pray for This."
            )
        ]),
        ExploreDetailSection(title: "Answered and Archived", rows: [
            ExploreDetailRow(
                systemImage: "checkmark.seal",
                title: "Answered",
                detail: "Mark a prayer answered, and add how. Answered Prayers keeps them all, to look back on."
            ),
            ExploreDetailRow(
                systemImage: "archivebox",
                title: "Archived",
                detail: "Stop praying for a topic without marking it answered. Its history is kept."
            )
        ]),
        ExploreDetailSection(title: "Share and Keep Private", rows: [
            ExploreDetailRow(
                systemImage: "square.and.arrow.up",
                title: "Share Requests",
                detail: "Send prayer requests to someone. They choose which to add to their own Prayer List."
            ),
            ExploreDetailRow(
                systemImage: "lock.shield",
                title: "Privacy",
                detail: "Request titles stay off Home and widgets unless you turn them on in Settings › Prayer Privacy. To lock the app, touch and hold its icon and choose Require Face ID."
            )
        ])
    ]

    // MARK: Saved Verses

    static let savedVersesDetails: [ExploreDetailSection] = [
        ExploreDetailSection(title: "Save and Find", rows: [
            ExploreDetailRow(
                systemImage: "heart",
                title: "Favorite a Verse",
                detail: "In the reader, touch and hold a verse and tap Favorite. Tap the heart again to remove it."
            ),
            ExploreDetailRow(
                systemImage: "arrow.up.arrow.down",
                title: "Sort",
                detail: "Show your verses by Recently Saved or in Bible Order. Touch and hold one to open it in the Bible, copy, share it, or change its flashcards progress."
            )
        ]),
        ExploreDetailSection(title: "Memorize", rows: [
            ExploreDetailRow(
                systemImage: "rectangle.on.rectangle.angled",
                title: "Flashcards",
                detail: "Practice as Flashcards, at the top of Saved Verses, turns your verses into a deck. Each verse you've practiced shows a badge, such as Learning or Memorized. Flashcards has its own page in Explore the App."
            )
        ]),
        ExploreDetailSection(title: "Keep Them in View", rows: [
            ExploreDetailRow(
                systemImage: "gamecontroller",
                title: "On the Games Tab",
                detail: "The Flashcards card on the Games tab shows how many of your saved verses are due, with a button to practice them."
            )
        ])
    ]

    // MARK: Flashcards

    static let flashcardsDetails: [ExploreDetailSection] = [
        ExploreDetailSection(title: "Practice", rows: [
            ExploreDetailRow(
                systemImage: "gamecontroller",
                title: "Two Ways In",
                detail: "Open Flashcards from Practice as Flashcards, at the top of Saved Verses, or from the Flashcards card on the Games tab, which shows how many verses are due."
            ),
            ExploreDetailRow(
                systemImage: "slider.horizontal.3",
                title: "Set Up a Session",
                detail: "Choose a way to practice, which verses (Due & New, All Verses, Recently Saved, Memorized, or one book), and how many cards. Total, Due, New, and Memorized show where you stand."
            ),
            ExploreDetailRow(
                systemImage: "hand.tap",
                title: "Turn the Card Over",
                detail: "Tap a card, or Show Answer, to see the other side. In Blanks, tap any blank to fill it in; taps on the verse itself don't turn the card. Once every blank is filled, grade the card without turning it. Read in Context, on the back, shows the verses around it."
            ),
            ExploreDetailRow(
                systemImage: "square.stack",
                title: "Five Ways to Practice",
                detail: "Verse: recite it from the reference. Reference: name where it's from. Blanks: fill in the missing words, which change each time. First Letters: recite it from the first letter of each word. Both show the reference to go on. Mixed: a different way on each card."
            ),
            ExploreDetailRow(
                systemImage: "lightbulb",
                title: "Hints and Typing",
                detail: "Hint shows the next word, fills in the first empty blank, or shows part of the reference. Turn on Type Your Answer to type it and see how close you came."
            )
        ]),
        ExploreDetailSection(title: "Learn It for Good", rows: [
            ExploreDetailRow(
                systemImage: "arrow.trianglehead.2.clockwise",
                title: "Practice Anytime",
                detail: "Practice any verse whenever you like: choose All Verses, Memorized, or a book, or Replay This Session when you finish. A verse that isn't due yet keeps its schedule, unless you miss it."
            ),
            ExploreDetailRow(
                systemImage: "hand.draw",
                title: "Swipe to Grade",
                detail: "Once a card is turned over, swipe right or tap Got It if you knew it. Swipe left or tap Again to see it later in the session. Swiped the wrong way? Undo, at the top, takes it back."
            ),
            ExploreDetailRow(
                systemImage: "calendar.badge.clock",
                title: "Remembers What You Know",
                detail: "Verses you know come back after a few days, then weeks, and memorized ones at least every two months. Ones you miss come back the next day. The summary shows when each verse comes back."
            ),
            ExploreDetailRow(
                systemImage: "plus.circle",
                title: "New Verses a Day",
                detail: "Due & New starts a few new verses each day (5 unless you change it), so reviews stay manageable however many verses you've saved."
            )
        ]),
        ExploreDetailSection(title: "Keep It Going", rows: [
            ExploreDetailRow(
                systemImage: "checklist",
                title: "Daily Steps",
                detail: "When verses are due, Daily Steps on Home can include reviewing them. Finishing a session checks it off."
            ),
            ExploreDetailRow(
                systemImage: "bell.badge",
                title: "Review Reminder",
                detail: "Turn on Review Reminder, on the Flashcards start screen or in Settings › Notifications, for a notification at a time you choose, only on days when verses are due."
            ),
            ExploreDetailRow(
                systemImage: "heart.text.square",
                title: "In Saved Verses",
                detail: "Each practiced verse shows how well you know it. Touch and hold one, then choose Flashcards to mark it memorized, reset its progress, or skip it in flashcards."
            )
        ])
    ]

    // MARK: Games

    static let gamesDetails: [ExploreDetailSection] = [
        ExploreDetailSection(title: "The Games", rows: [
            ExploreDetailRow(
                systemImage: "questionmark.bubble",
                title: "Questions",
                detail: "Trivia and Quiz test what you know. Countdown asks before time runs out, and Who has you guess the person."
            ),
            ExploreDetailRow(
                systemImage: "textformat.abc",
                title: "Words and Puzzles",
                detail: "WORD, Hangman, Scramble, Word Search, and Crossword, all with words from the Bible, and Book Order for the books themselves."
            )
        ]),
        ExploreDetailSection(title: "Keep Going", rows: [
            ExploreDetailRow(
                systemImage: "arrow.clockwise.heart",
                title: "Review Round",
                detail: "Questions you missed come back when they're due, up to 10 at a time."
            ),
            ExploreDetailRow(
                systemImage: "sparkles",
                title: "What to Play Next",
                detail: "The top of the Games tab suggests a game, such as one from today's Daily Steps on Home."
            ),
            ExploreDetailRow(
                systemImage: "chart.bar",
                title: "Your Progress",
                detail: "Each game shows how you're doing beside it. Stats › Game Stats has more."
            ),
            ExploreDetailRow(
                systemImage: "rectangle.on.rectangle.angled",
                title: "Flashcards",
                detail: "The Flashcards card shows how many of your saved verses are due. Tap it to practice them."
            )
        ])
    ]

    // MARK: Back Up & Restore

    static let backupDetails: [ExploreDetailSection] = [
        ExploreDetailSection(title: "Backups and iCloud", rows: [
            ExploreDetailRow(
                systemImage: "icloud",
                title: "iCloud Keeps Your Devices in Step",
                detail: "With iCloud on, your notes, highlights, favorites, bookmarks, and prayer lists sync to your other devices on their own. You don't need a backup for that."
            ),
            ExploreDetailRow(
                systemImage: "externaldrive",
                title: "A Backup Is a Copy You Keep",
                detail: "iCloud copies every change, including deletions. A backup is a snapshot from one moment that stays as it is, so you can get back something deleted later."
            )
        ]),
        ExploreDetailSection(title: "What's in a Backup", rows: [
            ExploreDetailRow(
                systemImage: "checklist",
                title: "Included",
                detail: "Notes, highlights, favorites, your bookmark, saved cross references, prayer lists, and reading plans."
            ),
            ExploreDetailRow(
                systemImage: "minus.circle",
                title: "Not Included",
                detail: "Stats and settings."
            ),
            ExploreDetailRow(
                systemImage: "lock",
                title: "Keep It Somewhere Private",
                detail: "The file isn't locked, and it holds your prayer list. Save it somewhere only you can open, such as your iCloud Drive."
            )
        ]),
        ExploreDetailSection(title: "Restoring", rows: [
            ExploreDetailRow(
                systemImage: "plus.circle",
                title: "Restoring Only Adds",
                detail: "Anything missing is added back. Anything already here stays as it is; nothing is changed or removed. What's restored syncs to your other devices."
            ),
            ExploreDetailRow(
                systemImage: "iphone",
                title: "Moving Without iCloud",
                detail: "Save a backup on one device, then restore it on the other."
            ),
            ExploreDetailRow(
                systemImage: "trash",
                title: "Before Deleting Everything",
                detail: "Delete All Data offers to save a backup first."
            )
        ])
    ]
}

private struct ExploreRow: View {
    let item: ExploreItem
    let isTried: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // At accessibility sizes the button goes below the text so the sentence keeps its width.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))

        layout {
            Label {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(item.title)
                            .font(.headline)
                        if isTried {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.subheadline)
                                .foregroundStyle(.green)
                                .accessibilityLabel("Tried")
                        }
                    }
                    Text(item.detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            } icon: {
                ExploreSymbolTile(systemImage: item.systemImage, tint: item.tint, size: 36)
            }
            .labelStyle(ExploreRowLabelStyle())
            .accessibilityElement(children: .combine)
            .frame(maxWidth: .infinity, alignment: .leading)

            if let feature = item.feature {
                ExploreTryItButton(item: item, feature: feature) {
                    Text("Try It")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .accessibilityLabel(Text("Try \(Text(item.title))"))
            }
        }
        .padding(.vertical, 4)
    }
}

/// How many of Explore's features this device has tried, above the list.
private struct ExploreProgressRow: View {
    let tried: Int
    let total: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(tried == total ? "You've tried them all" : "Features you've tried")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(tried) of \(total)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            ProgressView(value: Double(tried), total: Double(max(total, 1)))
                .tint(.green)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Tried \(tried) of \(total) features"))
    }
}

/// A list row's tile beside its text, top-aligned so a long description doesn't center it.
private struct ExploreRowLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .top, spacing: 12) {
            configuration.icon
            configuration.title
        }
    }
}

/// Try It: opens the feature. For a feature that lives on a Home card the person has hidden,
/// it first asks, once, whether to show the card.
struct ExploreTryItButton<Content: View>: View {
    let item: ExploreItem
    let feature: AppFeature
    @ViewBuilder let label: () -> Content

    @State private var asksToAddHomeCard = false

    var body: some View {
        Button(action: tryIt, label: label)
            .alert(addCardTitle, isPresented: $asksToAddHomeCard) {
                Button("Add to Home") { answer(addsCard: true) }
                Button("Not Now", role: .cancel) { answer(addsCard: false) }
            } message: {
                Text("You can show or hide it later here, or with Customize Home.")
            }
    }

    private var addCardTitle: Text {
        Text("Add the \(item.homeCard?.title ?? "") card to Home?")
    }

    private func tryIt() {
        ExploreFeaturesTip().complete()
        if item.asksToAddHomeCard,
           let card = item.homeCard,
           !ExploreProgress.hasAskedToAddHomeCard(for: feature),
           HomeLayoutStore().load().hidden.contains(card) {
            asksToAddHomeCard = true
        } else {
            AppFeatureLauncher.open(feature)
        }
    }

    /// Either answer opens the feature; without its card, Verse of the Day opens in the reader.
    private func answer(addsCard: Bool) {
        ExploreProgress.recordAskedToAddHomeCard(for: feature)
        if addsCard, let card = item.homeCard {
            let layout = HomeLayoutModel()
            layout.load()
            layout.hidden.remove(card)
            layout.save()
        }
        AppFeatureLauncher.open(feature)
    }
}

/// A feature's page: a header in the feature's color, Try It, the steps to find it, and a
/// card for its Home card, widget, and Siri phrase.
struct ExploreDetailView: View {
    let item: ExploreItem

    @AppStorage(AppStorageKey.exploreTriedTopics) private var triedRaw = ""
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var homeLayout = HomeLayoutModel()
    @State private var showsWidgetHelp = false

    private var steps: [ExploreStep] {
        horizontalSizeClass == .regular ? item.regularSteps ?? item.steps : item.steps
    }

    private var path: Text {
        horizontalSizeClass == .regular ? item.regularPath ?? item.path : item.path
    }

    private var isTried: Bool {
        ExploreProgress.triedIDs(from: triedRaw).contains(item.topic.storageID)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                header

                if let feature = item.feature {
                    actions(for: feature)
                } else if item.topic == .backup {
                    // Not an `AppFeature`, but a push away in the same More stack.
                    NavigationLink {
                        SettingsBackupView()
                    } label: {
                        Label("Open Back Up & Restore", systemImage: "externaldrive")
                            .font(.headline)
                            .foregroundStyle(item.onTint)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(item.tint)
                    .controlSize(.large)
                } else if item.topic == .flashcards {
                    // Not an `AppFeature`, but a push away in the same More stack.
                    NavigationLink {
                        FavoritesFlashcardsView()
                    } label: {
                        Label("Open Flashcards", systemImage: "rectangle.on.rectangle.angled")
                            .font(.headline)
                            .foregroundStyle(item.onTint)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(item.tint)
                    .controlSize(.large)
                } else if item.topic == .verseActions {
                    // Opens the reader; the steps below say what to do there. The checkmark
                    // waits until a verse's actions are actually opened.
                    Button(action: AppFeatureLauncher.openReader) {
                        Label("Open the Bible", systemImage: "book")
                            .font(.headline)
                            .foregroundStyle(item.onTint)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(item.tint)
                    .controlSize(.large)
                }

                ExploreCard("How to Find It") {
                    if steps.isEmpty {
                        Label {
                            path
                        } icon: {
                            Image(systemName: "signpost.right")
                                .foregroundStyle(item.accent)
                        }
                    } else {
                        ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                            ExploreStepRow(number: index + 1, step: step, tint: item.accent)
                        }
                    }
                }

                if item.homeCard != nil || item.widget != nil || item.siriPhrase != nil {
                    makeItYours
                }

                if item.topic == .shortcuts {
                    ExploreShortcutsCards(tint: item.accent)
                }

                if !item.details.isEmpty {
                    ExploreDetailCard(sections: item.details, tint: item.accent)
                }
            }
            .padding()
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .tabBarContentClearance()
        .background(AppBackgroundView(tab: .more))
        .navigationTitle(Text(item.title))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            homeLayout.load()
            ExploreFeaturesTip().complete()
        }
        .onNotification(.homeLayoutChanged) { homeLayout.load() }
        .sheet(isPresented: $showsWidgetHelp) {
            WidgetHelpSheet()
                .presentationDetents([.medium, .large])
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                ExploreSymbolTile(systemImage: item.systemImage, tint: item.tint, size: 56)
                Spacer()
                if isTried {
                    Label("Tried", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.green)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.green.opacity(0.15), in: Capsule())
                        .accessibilityLabel("You've tried this")
                }
            }
            Text(item.title)
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
            Text(item.detail)
                .font(.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            LinearGradient(
                colors: [item.tint.opacity(0.28), item.tint.opacity(0.06)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .clipShape(RoundedRectangle(cornerRadius: AppDesignMetrics.cardCornerRadius, style: .continuous))
        }
        .heroCardSurface()
    }

    // MARK: - Actions

    private func actions(for feature: AppFeature) -> some View {
        VStack(spacing: 10) {
            ExploreTryItButton(item: item, feature: feature) {
                Label("Try It", systemImage: "play.fill")
                    .font(.headline)
                    .foregroundStyle(item.onTint)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .tint(item.tint)
            .controlSize(.large)

            if AppFeatureLauncher.canShowMe(feature) {
                // Goes there and points at the control, so the way back is learned.
                Button {
                    AppFeatureLauncher.showMe(feature)
                } label: {
                    Label("Show Me Where to Tap", systemImage: "hand.point.up.left")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                .controlSize(.large)
            }
        }
    }

    // MARK: - Make It Yours

    private var makeItYours: some View {
        ExploreCard("Make It Yours") {
            if let card = item.homeCard {
                Toggle(isOn: homeCardShown(card)) {
                    ExploreOptionLabel(
                        systemImage: card.systemImage,
                        tint: item.accent,
                        title: "Show on Home",
                        // Not "The …": a title such as Your Progress reads wrong after it.
                        detail: item.homeCardDetail.map { Text($0) } ?? Text("\(card.title) card")
                    )
                }
                .tint(item.tint)
            }
            if let widget = item.widget {
                VStack(alignment: .leading, spacing: 8) {
                    ExploreOptionLabel(
                        systemImage: "square.grid.2x2",
                        tint: item.accent,
                        title: "Widget",
                        detail: Text(widget)
                    )
                    Button("How to Add a Widget") { showsWidgetHelp = true }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .tint(item.accent)
                        .padding(.leading, 48)
                }
            }
            if let siriPhrase = item.siriPhrase {
                ExploreOptionLabel(
                    systemImage: "mic.fill",
                    tint: item.accent,
                    title: "Siri",
                    detail: Text("Say \u{201C}\(Text(siriPhrase))\u{201D}")
                )
            }
        }
    }

    private func homeCardShown(_ card: HomeCardID) -> Binding<Bool> {
        Binding {
            !homeLayout.hidden.contains(card)
        } set: { shown in
            guard shown == homeLayout.hidden.contains(card) else { return }
            homeLayout.toggleHidden(card)
        }
    }
}

/// A rounded card on a feature's page, with an optional heading.
private struct ExploreCard<Content: View>: View {
    let title: LocalizedStringResource?
    @ViewBuilder let content: () -> Content

    init(_ title: LocalizedStringResource? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let title {
                Text(title)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
            }
            content()
        }
        .padding(AppDesignMetrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .heroCardSurface()
    }
}

/// A feature's symbol in white on a tile of its color, as on the Games headers.
struct ExploreSymbolTile: View {
    let systemImage: String
    let tint: Color
    var size: CGFloat = 36

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(tint.gradient, in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
            .shadow(color: tint.opacity(0.25), radius: 5, y: 3)
            .accessibilityHidden(true)
    }
}

/// A numbered step: its number in the feature's color, then the symbol and where to tap.
private struct ExploreStepRow: View {
    let number: Int
    let step: ExploreStep
    let tint: Color

    var body: some View {
        HStack(spacing: 12) {
            Text(number, format: .number)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(tint.opacity(0.15), in: Circle())
                .accessibilityHidden(true)
            if let systemImage = step.systemImage {
                Image(systemName: systemImage)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 24)
                    .accessibilityHidden(true)
            }
            Text(step.title)
                .font(.body)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("Step \(number): \(Text(step.title))"))
    }
}

/// Feature in Detail: one line until opened, so the page stays short for anyone who only
/// wanted the way there.
private struct ExploreDetailCard: View {
    let sections: [ExploreDetailSection]
    let tint: Color

    @State private var isExpanded = false

    /// The section titles, as a preview of what opening it shows.
    private var summary: String {
        sections.map { String(localized: $0.title) }.joined(separator: " · ")
    }

    var body: some View {
        ExploreCard {
            Button {
                withAnimation(.snappy) { isExpanded.toggle() }
            } label: {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Feature in Detail")
                            .font(.headline)
                        if !isExpanded {
                            Text(summary)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.down")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(tint)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isExpanded ? Text("Expanded") : Text("Collapsed"))
            .accessibilityHint(isExpanded ? Text("Hides the details") : Text("Shows the details"))

            if isExpanded {
                ExploreDetailSectionsView(sections: sections, tint: tint)
                    .transition(.opacity)
            }
        }
    }
}

/// A feature's detail sections, divided from each other. Used in Feature in Detail and in the
/// search screen's "What Can I Search For?" sheet.
struct ExploreDetailSectionsView: View {
    let sections: [ExploreDetailSection]
    let tint: Color
    /// Runs an example search in place, such as in the search screen already open. Without it,
    /// an example search opens a search page of its own.
    var onSearch: ((String) -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(sections.enumerated()), id: \.offset) { index, section in
                if index > 0 {
                    Divider()
                }
                VStack(alignment: .leading, spacing: 16) {
                    Text(section.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(tint)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(Array(section.rows.enumerated()), id: \.offset) { _, row in
                        ExploreDetailRowView(row: row, tint: tint, onSearch: onSearch)
                    }
                }
            }
        }
    }
}

/// A row in Feature in Detail, with its examples to try beneath it.
private struct ExploreDetailRowView: View {
    let row: ExploreDetailRow
    let tint: Color
    let onSearch: ((String) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ExploreOptionLabel(systemImage: row.systemImage, tint: tint, title: row.title, detail: Text(row.detail))

            if !row.examples.isEmpty {
                // In line with the title, past the row's symbol.
                PassageFlowLayout(spacing: 8) {
                    ForEach(row.examples, id: \.self) { example in
                        exampleButton(example)
                    }
                }
                .padding(.leading, 48)
            }
        }
    }

    @ViewBuilder
    private func exampleButton(_ example: ExploreExample) -> some View {
        switch example.action {
        case .search:
            if let onSearch {
                Button {
                    onSearch(example.title)
                } label: {
                    ExampleChip(title: example.title, systemImage: "magnifyingglass", tint: tint)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Search for \(example.title)"))
            } else {
                NavigationLink {
                    SearchView(initialQuery: example.title)
                } label: {
                    ExampleChip(title: example.title, systemImage: "magnifyingglass", tint: tint)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Search for \(example.title)"))
            }
        case .study(let destination):
            // Opens in the Bible tab, where Bible Study lives.
            Button {
                AppRouter.shared.open(.bibleStudyDestination(destination))
            } label: {
                ExampleChip(title: example.title, systemImage: "arrow.up.forward", tint: tint)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Open \(example.title) in Bible Study"))
        }
    }
}

/// An example's capsule: what it searches for or opens, in the feature's color.
private struct ExampleChip: View {
    let title: String
    let systemImage: String
    let tint: Color

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(tint)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(tint.opacity(0.12), in: Capsule())
    }
}

/// An option's symbol on a circle of the feature's color, beside a title and a description.
private struct ExploreOptionLabel: View {
    let systemImage: String
    let tint: Color
    var title: LocalizedStringResource? = nil
    var detail: Text? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 36, height: 36)
                .background(tint.opacity(0.15), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                if let title {
                    Text(title)
                        .font(.body.weight(.semibold))
                }
                if let detail {
                    detail
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(minHeight: 36)
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Siri & Shortcuts' page: what to say, and the way into the Shortcuts app.
private struct ExploreShortcutsCards: View {
    let tint: Color

    var body: some View {
        ExploreCard("Say to Siri") {
            ForEach(ExploreSection.siriPhrases, id: \.key) { phrase in
                ExploreOptionLabel(
                    systemImage: "mic.fill",
                    tint: tint,
                    detail: Text("\u{201C}\(Text(phrase))\u{201D}").foregroundStyle(.primary)
                )
            }
            Text("These work without any setup. You'll also find them in Spotlight, and can put one on the Action button in Settings › Action Button.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }

        ShortcutsLink()
            .shortcutsLinkStyle(.automaticOutline)
            .frame(maxWidth: .infinity)
    }
}

private struct WidgetHelpSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Label("Touch and hold an empty area of your Home Screen until the apps jiggle.", systemImage: "hand.tap")
                    Label("Tap Edit, then Add Widget.", systemImage: "plus.circle")
                    Label("Search for Bible, choose a widget and size, then tap Add Widget.", systemImage: "magnifyingglass")
                } header: {
                    Text("Home Screen")
                }

                Section {
                    Label("Touch and hold the Lock Screen, tap Customize, then Lock Screen, and tap the area below the time.", systemImage: "lock")
                    Label("Open Control Center, tap the plus button at the top left, then Add a Control, and search for Bible.", systemImage: "switch.2")
                } header: {
                    Text("Lock Screen & Control Center")
                }

                Section {
                    Text("Verse of the Day, Continue Reading, Reading Plan, Pinned Verse, and Guided Prayer, with Start Prayer for the Lock Screen and Control Center.")
                } header: {
                    Text("The Widgets")
                } footer: {
                    Text("To keep a verse on its widget, touch and hold the verse in the reader, tap More, and choose Show on Widget.")
                }
            }
            .navigationTitle("Add a Widget")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

#Preview {
    NavigationStack {
        ExploreView()
    }
}

#Preview("Verse of the Day page") {
    NavigationStack {
        if let item = ExploreSection.item(for: .feature(.verseOfDay)) {
            ExploreDetailView(item: item)
        }
    }
}
