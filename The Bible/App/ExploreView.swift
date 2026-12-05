import AppIntents
import SwiftUI

/// More › Explore the App: every main feature in a sentence, with Try It to go straight there.
/// Tapping a feature opens its page: how to find it, its Home card, and its widget and Siri
/// phrase. Features this device has used get a checkmark.
struct ExploreView: View {
    @AppStorage(AppStorageKey.exploreTriedTopics) private var triedRaw = ""

    var body: some View {
        let tried = ExploreProgress.triedIDs(from: triedRaw)

        List {
            Text("Tap a feature to learn more, or Try It to go straight there.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .listRowBackground(Color.clear)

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
    /// Whether Try It first offers to add `homeCard`, for a feature that lives on Home.
    var asksToAddHomeCard = false
    /// The widget or control for this feature, in a sentence.
    var widget: LocalizedStringResource? = nil
    /// A phrase from `BibleAppShortcuts` that opens this feature. Keep the two in step.
    var siriPhrase: LocalizedStringResource? = nil

    var id: ExploreTopic { topic }

    /// The feature Try It opens; nil for Siri & Shortcuts, which can't be opened.
    var feature: AppFeature? {
        if case .feature(let feature) = topic { feature } else { nil }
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
                    siriPhrase: "Today's verse in The Bible"
                ),
                ExploreItem(
                    topic: .feature(.verseByVerse),
                    title: "Verse by Verse",
                    detail: "Read one verse at a time, with nothing else on screen.",
                    systemImage: "arrow.up.left.and.arrow.down.right",
                    path: Text("Bible › open a chapter › \(Image(systemName: "ellipsis.circle")) › Read Verse by Verse"),
                    regularPath: Text("Bible › open a chapter › \(Image(systemName: "arrow.up.left.and.arrow.down.right")), top right"),
                    siriPhrase: "Read verse by verse in The Bible"
                ),
                ExploreItem(
                    topic: .feature(.readingPlans),
                    title: "Reading Plans",
                    detail: "Follow a plan through a book or the whole Bible, or build your own.",
                    systemImage: "calendar.badge.checkmark",
                    path: Text("Bible › Reading Plans"),
                    homeCard: .readingPlan,
                    widget: "The Reading Plan widget shows today's reading and your progress.",
                    siriPhrase: "Open my reading plan in The Bible"
                ),
                ExploreItem(
                    topic: .feature(.search),
                    title: "Search",
                    detail: "Find words, topics such as the Lord's Prayer, or references such as John 3:16.",
                    systemImage: "magnifyingglass",
                    path: Text("Bible › the magnifying glass at the top"),
                    siriPhrase: "Search in The Bible"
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
                    homeCard: .study
                )
            ]
        case .keep:
            [
                ExploreItem(
                    topic: .feature(.notes),
                    title: "Notes",
                    detail: "Write notes with #tags. References such as John 3:16 become links to the verse.",
                    systemImage: "note.text",
                    path: Text("The Notes tab")
                ),
                ExploreItem(
                    topic: .feature(.savedVerses),
                    title: "Saved Verses",
                    detail: "The verses you've favorited, with flashcards to help you memorize them.",
                    systemImage: "heart",
                    path: Text("More › Saved Verses"),
                    homeCard: .savedVerses,
                    widget: "The Pinned Verse widget keeps a verse in view, such as one you're memorizing. In the reader, touch and hold a verse and choose Show on Widget."
                )
            ]
        case .pray:
            [
                ExploreItem(
                    topic: .feature(.prayerList),
                    title: "Prayer List",
                    detail: "Keep the people and needs you're praying for, and mark prayers answered.",
                    systemImage: "hands.sparkles",
                    path: Text("More › Prayer List"),
                    siriPhrase: "Open my prayer list in The Bible"
                ),
                ExploreItem(
                    topic: .feature(.guidedPrayer),
                    title: "Guided Prayer",
                    detail: "Pray through your list one topic at a time, each with a verse, with an optional timer.",
                    systemImage: "list.bullet.rectangle",
                    path: Text("More › Prayer List › Prepare to Pray"),
                    widget: "The Guided Prayer widget, and the Start Prayer control on the Lock Screen and in Control Center, begin a prayer in one tap.",
                    siriPhrase: "Pray with The Bible"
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
                    siriPhrase: "Play a game in The Bible"
                ),
                ExploreItem(
                    topic: .feature(.stats),
                    title: "Stats",
                    detail: "Your reading, prayer, and study time, your streaks, and the books you've read.",
                    systemImage: "chart.bar",
                    path: Text("More › Stats"),
                    homeCard: .streaks
                )
            ]
        case .beyond:
            [
                ExploreItem(
                    topic: .shortcuts,
                    title: "Siri & Shortcuts",
                    detail: "Ask Siri to open a prayer, your reading, or the verse of the day, or put one on the Action button.",
                    systemImage: "mic",
                    path: Text("Siri, Spotlight, the Shortcuts app, or the Action button")
                )
            ]
        }
    }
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
                Image(systemName: item.systemImage)
                    .foregroundStyle(.tint)
            }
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

/// A feature's page: what it is, Try It, how to find it, its Home card, and its widget and
/// Siri phrase.
struct ExploreDetailView: View {
    let item: ExploreItem

    @AppStorage(AppStorageKey.exploreTriedTopics) private var triedRaw = ""
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var homeLayout = HomeLayoutModel()
    @State private var showsWidgetHelp = false

    private var path: Text {
        horizontalSizeClass == .regular ? item.regularPath ?? item.path : item.path
    }

    private var isTried: Bool {
        ExploreProgress.triedIDs(from: triedRaw).contains(item.topic.storageID)
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Image(systemName: item.systemImage)
                        .font(.largeTitle)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                    Text(item.detail)
                        .font(.body)
                    if isTried {
                        Label("You've tried this", systemImage: "checkmark.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(.green)
                    }
                }
                .padding(.vertical, 6)
            }
            .listRowBackground(HeroCardListRowBackground())

            if let feature = item.feature {
                Section {
                    ExploreTryItButton(item: item, feature: feature) {
                        Label("Try It", systemImage: "arrow.forward.circle")
                    }
                    if AppFeatureLauncher.canShowMe(feature) {
                        // Goes there and points at the control, so the way back is learned.
                        Button {
                            AppFeatureLauncher.showMe(feature)
                        } label: {
                            Label("Show Me Where to Tap", systemImage: "hand.point.up.left")
                        }
                    }
                }
                .listRowBackground(HeroCardListRowBackground())
            }

            Section("How to Find It") {
                Label {
                    path
                } icon: {
                    Image(systemName: "signpost.right")
                        .foregroundStyle(.tint)
                }
            }
            .listRowBackground(HeroCardListRowBackground())

            if let card = item.homeCard {
                Section {
                    Toggle(isOn: homeCardShown(card)) {
                        Label("Show on Home", systemImage: card.systemImage)
                    }
                } header: {
                    Text("Home")
                } footer: {
                    Text("Shows the \(card.title) card on Home. Customize Home arranges all your cards.")
                }
                .listRowBackground(HeroCardListRowBackground())
            }

            if item.widget != nil || item.siriPhrase != nil {
                Section("Also Available") {
                    if let widget = item.widget {
                        VStack(alignment: .leading, spacing: 8) {
                            Label {
                                Text(widget)
                            } icon: {
                                Image(systemName: "square.grid.2x2")
                                    .foregroundStyle(.tint)
                            }
                            Button("How to Add a Widget") { showsWidgetHelp = true }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                        }
                        .padding(.vertical, 2)
                    }
                    if let siriPhrase = item.siriPhrase {
                        Label {
                            Text("Say \u{201C}\(Text(siriPhrase))\u{201D} to Siri.")
                        } icon: {
                            Image(systemName: "mic")
                                .foregroundStyle(.tint)
                        }
                    }
                }
                .listRowBackground(HeroCardListRowBackground())
            }

            if item.topic == .shortcuts {
                ExploreShortcutsSections()
            }
        }
        .scrollContentBackground(.hidden)
        .tabBarContentClearance()
        .background(AppBackgroundView(tab: .more))
        .navigationTitle(Text(item.title))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { homeLayout.load() }
        .onNotification(.homeLayoutChanged) { homeLayout.load() }
        .sheet(isPresented: $showsWidgetHelp) {
            WidgetHelpSheet()
                .presentationDetents([.medium, .large])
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

/// Siri & Shortcuts' page: what to say, and the way into the Shortcuts app.
private struct ExploreShortcutsSections: View {
    /// The first phrase of each shortcut in `BibleAppShortcuts`. Keep the two in step.
    private static let phrases: [LocalizedStringResource] = [
        "Pray with The Bible",
        "Continue reading in The Bible",
        "Today's verse in The Bible",
        "Open my prayer list in The Bible",
        "Open my reading plan in The Bible",
        "Read verse by verse in The Bible",
        "Search in The Bible",
        "Play a game in The Bible"
    ]

    var body: some View {
        Section {
            ForEach(Self.phrases, id: \.key) { phrase in
                Text("\u{201C}\(Text(phrase))\u{201D}")
            }
        } header: {
            Text("Say to Siri")
        } footer: {
            Text("These work without any setup. You'll also find them in Spotlight, and can put one on the Action button in Settings › Action Button.")
        }
        .listRowBackground(HeroCardListRowBackground())

        Section {
            ShortcutsLink()
                .shortcutsLinkStyle(.automaticOutline)
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
        }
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
                    Text("To keep a verse on its widget, touch and hold the verse in the reader and choose Show on Widget.")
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
