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
    /// The feature's color on its page, matching its Home card where it has one.
    var tint: Color = .accentColor
    /// How to get there, one tap at a time, on iPhone and in narrow iPad windows. Pages
    /// without steps show `path` instead.
    var steps: [ExploreStep] = []
    /// The steps on a full-width iPad, where they differ.
    var regularSteps: [ExploreStep]? = nil

    var id: ExploreTopic { topic }

    /// The color for small text and symbols on light backgrounds. Yellow is too pale to
    /// read there, so it deepens to gold.
    var accent: Color {
        tint == .yellow ? Color(red: 0.72, green: 0.5, blue: 0) : tint
    }

    /// Text on a filled button of `tint`: dark on yellow, which white can't be read on.
    var onTint: Color {
        tint == .yellow ? .black : .white
    }

    /// The feature Try It opens; nil for Siri & Shortcuts, which can't be opened.
    var feature: AppFeature? {
        if case .feature(let feature) = topic { feature } else { nil }
    }
}

/// One step on the way to a feature: where to tap, with the symbol it shows if it has one.
struct ExploreStep {
    let title: LocalizedStringResource
    var systemImage: String? = nil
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
                    siriPhrase: "Today's verse in The Bible",
                    tint: .orange,
                    steps: [
                        ExploreStep(title: "Home", systemImage: "house"),
                        ExploreStep(title: "The Verse of the Day card", systemImage: "sun.max")
                    ]
                ),
                ExploreItem(
                    topic: .feature(.verseByVerse),
                    title: "Verse by Verse",
                    detail: "Read one verse at a time, with nothing else on screen.",
                    systemImage: "arrow.up.left.and.arrow.down.right",
                    path: Text("Bible › open a chapter › \(Image(systemName: "ellipsis.circle")) › Read Verse by Verse"),
                    regularPath: Text("Bible › open a chapter › \(Image(systemName: "arrow.up.left.and.arrow.down.right")), top right"),
                    siriPhrase: "Read verse by verse in The Bible",
                    tint: .blue,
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
                    tint: .indigo,
                    steps: [
                        ExploreStep(title: "Bible", systemImage: "book"),
                        ExploreStep(title: "The magnifying glass at the top", systemImage: "magnifyingglass")
                    ]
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
                    ]
                )
            ]
        case .keep:
            [
                ExploreItem(
                    topic: .feature(.notes),
                    title: "Notes",
                    detail: "Write notes with #tags. References such as John 3:16 become links to the verse.",
                    systemImage: "note.text",
                    path: Text("The Notes tab"),
                    tint: .yellow,
                    steps: [
                        ExploreStep(title: "The Notes tab", systemImage: "highlighter")
                    ]
                ),
                ExploreItem(
                    topic: .feature(.savedVerses),
                    title: "Saved Verses",
                    detail: "The verses you've favorited, with flashcards to help you memorize them.",
                    systemImage: "heart",
                    path: Text("More › Saved Verses"),
                    homeCard: .savedVerses,
                    widget: "The Pinned Verse widget keeps a verse in view, such as one you're memorizing. In the reader, touch and hold a verse and choose Show on Widget.",
                    tint: .pink,
                    steps: [
                        ExploreStep(title: "More", systemImage: "ellipsis.circle"),
                        ExploreStep(title: "Saved Verses", systemImage: "heart")
                    ]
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
                    siriPhrase: "Open my prayer list in The Bible",
                    tint: .purple,
                    steps: [
                        ExploreStep(title: "More", systemImage: "ellipsis.circle"),
                        ExploreStep(title: "Prayer List", systemImage: "hands.sparkles")
                    ]
                ),
                ExploreItem(
                    topic: .feature(.guidedPrayer),
                    title: "Guided Prayer",
                    detail: "Pray through your list one topic at a time, each with a verse, with an optional timer.",
                    systemImage: "list.bullet.rectangle",
                    path: Text("More › Prayer List › Prepare to Pray"),
                    widget: "The Guided Prayer widget, and the Start Prayer control on the Lock Screen and in Control Center, begin a prayer in one tap.",
                    siriPhrase: "Pray with The Bible",
                    tint: .purple,
                    steps: [
                        ExploreStep(title: "More", systemImage: "ellipsis.circle"),
                        ExploreStep(title: "Prayer List", systemImage: "hands.sparkles"),
                        ExploreStep(title: "Prepare to Pray", systemImage: "list.bullet.rectangle")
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
                    ]
                ),
                ExploreItem(
                    topic: .feature(.stats),
                    title: "Stats",
                    detail: "Your reading, prayer, and study time, your streaks, and the books you've read.",
                    systemImage: "chart.bar",
                    path: Text("More › Stats"),
                    homeCard: .streaks,
                    tint: .orange,
                    steps: [
                        ExploreStep(title: "More", systemImage: "ellipsis.circle"),
                        ExploreStep(title: "Stats", systemImage: "chart.bar")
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
                    tint: .pink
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
            }
            .padding()
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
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
                        detail: Text("The \(card.title) card")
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
        ExploreCard("Say to Siri") {
            ForEach(Self.phrases, id: \.key) { phrase in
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

#Preview("Verse of the Day page") {
    NavigationStack {
        if let item = ExploreSection.item(for: .feature(.verseOfDay)) {
            ExploreDetailView(item: item)
        }
    }
}
