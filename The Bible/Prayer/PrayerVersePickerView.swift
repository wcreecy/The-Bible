import SwiftUI

/// Finds verses for a prayer topic with the same search as the Search screen: words
/// ("peace"), topics ("Lord's Prayer"), or references ("Philippians 4:6–7").
struct PrayerVersePickerView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var references: [String]

    @State private var model = BibleSearchModel()

    private static let suggestions = ["peace", "strength", "healing", "Psalm 23", "Philippians 4:6-7"]

    /// A typed passage the verse results don't cover on their own: a range or a chapter.
    private var typedPassage: PrayerPassage? {
        guard let parsed = PassageReferenceParser.parse(model.trimmedQuery),
              parsed.startVerse == nil || parsed.endVerse != parsed.startVerse || !parsed.isSingleChapter else { return nil }
        return PrayerPassageText.passage(for: parsed.displayTitle, in: BibleData.books)
    }

    var body: some View {
        List {
            if !model.canSearch {
                introSection
            } else {
                if let typedPassage {
                    Section("Passage") {
                        row(reference: typedPassage.reference, text: AttributedString(typedPassage.text))
                    }
                }

                if !model.termMatches.isEmpty {
                    Section("Bible Topics") {
                        ForEach(model.termMatches) { term in
                            termRow(term)
                        }
                    }
                }

                Section {
                    ForEach(model.results.filter { !$0.isOmitted }) { result in
                        row(
                            reference: "\(result.bookName) \(result.chapterNumber):\(result.verseNumber)",
                            text: model.highlightedText(for: result)
                        )
                    }
                } header: {
                    Text(model.statusText)
                }
            }
        }
        .searchable(
            text: $model.query,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: "Search words, topics, or a reference"
        )
        .autocorrectionDisabled()
        .navigationTitle("Add Verses")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done", role: .confirm) {
                    model.saveRecentSearch()
                    dismiss()
                }
            }
        }
    }

    private var introSection: some View {
        Section {
            Text("Search for a word, a topic, or a reference, then tap the verses to add.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            ForEach(Self.suggestions + model.recentSearches.filter { !Self.suggestions.contains($0) }, id: \.self) { suggestion in
                Button {
                    model.query = suggestion
                } label: {
                    Label(suggestion, systemImage: model.recentSearches.contains(suggestion) ? "clock" : "magnifyingglass")
                }
            }
        }
    }

    private func row(reference: String, text: AttributedString) -> some View {
        let isAdded = references.contains(reference)
        return Button {
            toggle(reference)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(text)
                        .font(.body)
                        .foregroundStyle(.primary)
                        .lineLimit(3)
                    Text(reference)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Image(systemName: isAdded ? "checkmark.circle.fill" : "plus.circle")
                    .font(.title3)
                    .foregroundStyle(isAdded ? Color.accentColor : .secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityValue(isAdded ? "Added" : "")
        .accessibilityHint(isAdded ? "Removes this verse" : "Adds this verse")
    }

    private func termRow(_ term: BibleTerm) -> some View {
        let passages = model.allowedBookNames.map { allowed in
            term.passages.filter { allowed.contains($0.bookName) }
        } ?? term.passages

        return VStack(alignment: .leading, spacing: 8) {
            Text(term.term)
                .font(.headline)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(passages.prefix(8)) { passage in
                        let isAdded = references.contains(passage.displayTitle)
                        Button {
                            toggle(passage.displayTitle)
                        } label: {
                            Label(passage.displayTitle, systemImage: isAdded ? "checkmark" : "plus")
                                .font(.subheadline.weight(.medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    isAdded ? Color.accentColor.opacity(0.2) : Color.secondary.opacity(0.12),
                                    in: Capsule()
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isAdded ? .isSelected : [])
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func toggle(_ reference: String) {
        Haptics.selection()
        if let index = references.firstIndex(of: reference) {
            references.remove(at: index)
        } else {
            references.append(reference)
        }
    }
}

#Preview {
    @Previewable @State var references = ["Philippians 4:6–7"]
    NavigationStack {
        PrayerVersePickerView(references: $references)
    }
}
