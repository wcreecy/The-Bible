import SwiftData
import SwiftUI

/// Chooses how to practice and which verses, before a session starts.
struct FlashcardSetupView: View {
    let favorites: [Favorite]
    @Binding var mode: FlashcardMode
    @Binding var wordsHidden: FlashcardWordsHidden
    @Binding var sessionSize: FlashcardSessionSize
    @Binding var typesAnswer: Bool
    @Binding var filter: FlashcardDeckFilter
    let tint: Color
    let onStart: ([PersistentIdentifier]) -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var entries: [FlashcardDeck.Entry<PersistentIdentifier>] {
        favorites.map(FlashcardDeck.Entry.init)
    }

    private var counts: FlashcardDeck.Counts {
        FlashcardDeck.counts(for: entries)
    }

    /// Books with a saved verse, in Bible order.
    private var books: [String] {
        let saved = Set(favorites.map(\.bookName))
        let ordered = BibleData.books.map(\.name).filter(saved.contains)
        // Before the Bible loads, fall back to alphabetical.
        return ordered.isEmpty ? saved.sorted() : ordered
    }

    private var cardCount: Int {
        FlashcardDeck.select(from: entries, filter: filter, limit: sessionSize.limit).count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Cards you know come back less often. Ones you miss come back tomorrow.")
                    .gameStartDescriptionStyle(title: "Flashcards", systemImage: "rectangle.on.rectangle.angled", tint: tint)

                overview

                section("Practice") {
                    modeGrid
                    if mode == .blanks || mode == .mixed {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Words Hidden")
                                .font(.subheadline.weight(.semibold))
                            Picker("Words Hidden", selection: $wordsHidden) {
                                ForEach(FlashcardWordsHidden.allCases) { amount in
                                    Text(amount.title).tag(amount)
                                }
                            }
                            .pickerStyle(.segmented)
                        }
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }

                section("Session") {
                    deckRow
                    Divider()
                    HStack {
                        Text("Cards")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Picker("Cards", selection: $sessionSize) {
                            ForEach(FlashcardSessionSize.allCases) { size in
                                Text(size.title).tag(size)
                            }
                        }
                        .pickerStyle(.segmented)
                        .fixedSize()
                    }
                    Divider()
                    Toggle(isOn: $typesAnswer) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Type Your Answer")
                                .font(.subheadline.weight(.semibold))
                            Text(mode == .blanks ? "Blanks are filled in by tapping, so there’s nothing to type." : "Type the verse or reference, and see how close you came.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .tint(tint)
                    .disabled(mode == .blanks)
                }
            }
            .gameStartScreenStyle()
            .animation(.snappy, value: mode)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            startBar
        }
    }

    // MARK: - Overview

    private var overview: some View {
        HStack(spacing: 10) {
            MetricChip(title: String(localized: "Due"), value: counts.due.formatted(), tint: .orange, fillsWidth: true)
            MetricChip(title: String(localized: "New"), value: counts.new.formatted(), tint: tint, fillsWidth: true)
            MetricChip(title: String(localized: "Memorized"), value: counts.memorized.formatted(), tint: .green, fillsWidth: true)
        }
    }

    // MARK: - Mode

    private var modeGrid: some View {
        let columns = [GridItem(.adaptive(minimum: horizontalSizeClass == .regular ? 200 : 150), spacing: 10)]
        return LazyVGrid(columns: columns, spacing: 10) {
            ForEach(FlashcardMode.allCases) { option in
                modeTile(option)
            }
        }
    }

    private func modeTile(_ option: FlashcardMode) -> some View {
        let isSelected = mode == option
        return Button {
            Haptics.selection()
            mode = option
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: option.systemImage)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(isSelected ? .white : tint)
                        .frame(width: 36, height: 36)
                        .background(isSelected ? AnyShapeStyle(tint.gradient) : AnyShapeStyle(tint.opacity(0.12)), in: .rect(cornerRadius: 10))
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(tint)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                Text(option.title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text(option.detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 130, alignment: .topLeading)
            .background(.background.opacity(isSelected ? 0.9 : 0.5), in: .rect(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(isSelected ? tint : .secondary.opacity(0.2), lineWidth: isSelected ? 2 : 1)
            }
            .contentShape(.rect(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Deck

    private var deckRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Verses")
                    .font(.subheadline.weight(.semibold))
                Text(deckDetail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Menu {
                Picker("Verses", selection: $filter) {
                    Text("Due & New").tag(FlashcardDeckFilter.due)
                    Text("All Verses").tag(FlashcardDeckFilter.all)
                    Text("Recently Saved").tag(FlashcardDeckFilter.recentlySaved)
                }
                if books.count > 1 {
                    Picker("Book", selection: $filter) {
                        ForEach(books, id: \.self) { book in
                            Text(book).tag(FlashcardDeckFilter.book(book))
                        }
                    }
                    .pickerStyle(.menu)
                }
            } label: {
                HStack(spacing: 4) {
                    Text(filterTitle)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption)
                }
                .font(.subheadline.weight(.semibold))
            }
            .tint(tint)
        }
    }

    private var filterTitle: String {
        switch filter {
        case .due: String(localized: "Due & New")
        case .all: String(localized: "All Verses")
        case .recentlySaved: String(localized: "Recently Saved")
        case .book(let name): name
        }
    }

    private var deckDetail: String {
        switch filter {
        case .due:
            if counts.due + counts.new > 0 {
                return String(localized: "Reviews that are due, then verses you haven’t practiced.")
            }
            if let next = counts.nextDue {
                return String(localized: "You’re all caught up. The next review is \(next.formatted(.relative(presentation: .named))).")
            }
            return String(localized: "You’re all caught up.")
        case .all:
            return String(localized: "Every saved verse, in a random order.")
        case .recentlySaved:
            return String(localized: "Your \(FlashcardDeckFilter.recentCount) newest saved verses.")
        case .book(let name):
            return String(localized: "Saved verses from \(name).")
        }
    }

    // MARK: - Start

    private var startBar: some View {
        VStack(spacing: 6) {
            GameStartActionBar(
                cardCount == 1 ? "Practice 1 Card" : "Practice \(cardCount) Cards",
                tint: tint,
                isEnabled: cardCount > 0
            ) {
                onStart(FlashcardDeck.select(from: entries, filter: filter, limit: sessionSize.limit))
            }
            .keyboardShortcut(.defaultAction)
            if cardCount == 0 {
                Button("Practice All Verses Instead") {
                    filter = .all
                }
                .font(.footnote.weight(.semibold))
                .tint(tint)
            }
        }
        .frame(maxWidth: 620)
        .frame(maxWidth: .infinity)
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private func section<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.title3.weight(.semibold))
            GameSplashConfigurationCard {
                content()
            }
        }
    }
}
