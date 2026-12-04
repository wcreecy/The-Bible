import SwiftUI
import SwiftData

/// Where the verse shown during a prayer session comes from.
enum PrayerVerseSource: String, CaseIterable, Identifiable {
    case verseOfDay
    case pinned
    case favorite

    var id: String { rawValue }

    var title: String {
        switch self {
        case .verseOfDay: "Verse of the Day"
        case .pinned: "Pinned Verse"
        case .favorite: "A Favorite"
        }
    }

    var systemImage: String {
        switch self {
        case .verseOfDay: "sun.max"
        case .pinned: "pin"
        case .favorite: "heart"
        }
    }
}

/// A verse to dwell on while the timer runs: Verse of the Day, the pinned verse, or a
/// favorite. Falls back to the Verse of the Day when the chosen source is empty.
struct PrayerMeditationVerse: View {
    let verseOfDay: HomeVerseRef?
    let tint: Color

    @AppStorage(AppStorageKey.prayerTimerVerseSource) private var sourceRaw = PrayerVerseSource.verseOfDay.rawValue
    @Query(sort: [SortDescriptor(\Favorite.createdAt)]) private var favorites: [Favorite]

    private var source: PrayerVerseSource {
        PrayerVerseSource(rawValue: sourceRaw) ?? .verseOfDay
    }

    private var pinnedVerse: HomeVerseRef? {
        guard let shared = UserDefaults(suiteName: AppIdentifiers.appGroup),
              let book = shared.string(forKey: AppStorageKey.pinnedVerseBook), !book.isEmpty else { return nil }
        let chapter = shared.integer(forKey: AppStorageKey.pinnedVerseChapter)
        let verse = shared.integer(forKey: AppStorageKey.pinnedVerseNumber)
        let text = shared.string(forKey: AppStorageKey.pinnedVerseText) ?? ""
        guard chapter > 0, verse > 0, !text.isEmpty else { return nil }
        return HomeVerseRef(bookName: book, chapterNumber: chapter, verseNumber: verse, verseText: text)
    }

    /// One favorite per day, so the verse stays put through a session.
    private var favoriteVerse: HomeVerseRef? {
        guard !favorites.isEmpty else { return nil }
        let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        let favorite = favorites[day % favorites.count]
        return HomeVerseRef(
            bookName: favorite.bookName,
            chapterNumber: favorite.chapterNumber,
            verseNumber: favorite.verseNumber,
            verseText: favorite.verseText
        )
    }

    private func verse(for source: PrayerVerseSource) -> HomeVerseRef? {
        switch source {
        case .verseOfDay: verseOfDay
        case .pinned: pinnedVerse
        case .favorite: favoriteVerse
        }
    }

    var body: some View {
        let shown = verse(for: source) ?? verseOfDay

        if let shown, !shown.verseText.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("\(shown.bookName) \(shown.chapterNumber):\(shown.verseNumber)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(tint)

                    Spacer()

                    Menu {
                        Picker("Verse", selection: $sourceRaw) {
                            ForEach(PrayerVerseSource.allCases) { option in
                                Label(option.title, systemImage: option.systemImage)
                                    .tag(option.rawValue)
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("Choose verse")
                }

                Text("“\(shown.verseText)”")
                    .font(.callout.italic())
                    .foregroundStyle(.primary)
                    .lineLimit(5)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
            .background {
                RoundedRectangle(cornerRadius: AppDesignMetrics.compactControlCornerRadius, style: .continuous)
                    .fill(tint.opacity(0.08))
            }
            .accessibilityElement(children: .contain)
        }
    }
}
