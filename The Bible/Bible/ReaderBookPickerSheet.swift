import SwiftUI

/// The reader's "Choose a Book" sheet. Typing a reference such as "John 3:16" offers to open it
/// directly; otherwise the list narrows to matching book names. With nothing typed, books are
/// grouped by kind, and the list opens at the book being read, marked.
///
/// Given `onSelectChapter`, choosing a book shows its chapters instead of opening the book.
struct ReaderBookPickerSheet: View {
    typealias ResolvedReference = (reference: ScriptureRef, book: Book, chapter: Chapter)

    /// Owned by the reader so the query survives dismissing with Cancel.
    @Binding var searchText: String
    /// The book being read, marked in the list and scrolled to when the sheet opens.
    var currentBookName: String? = nil
    /// The chapter being read, marked in its book's chapter grid.
    var currentChapterNumber: Int? = nil
    let onSelectBook: (Book) -> Void
    var onSelectChapter: ((Book, Chapter) -> Void)? = nil
    let onSelectReference: (ResolvedReference) -> Void
    let onCancel: () -> Void
    @State private var pencilTracker = PencilHoverTracker<String>()
    /// Names of the books whose chapters are shown, pushed over the book list.
    @State private var path: [String] = []

    init(
        searchText: Binding<String>,
        currentBookName: String? = nil,
        currentChapterNumber: Int? = nil,
        onSelectBook: @escaping (Book) -> Void,
        onSelectChapter: ((Book, Chapter) -> Void)? = nil,
        onSelectReference: @escaping (ResolvedReference) -> Void,
        onCancel: @escaping () -> Void
    ) {
        _searchText = searchText
        self.currentBookName = currentBookName
        self.currentChapterNumber = currentChapterNumber
        self.onSelectBook = onSelectBook
        self.onSelectChapter = onSelectChapter
        self.onSelectReference = onSelectReference
        self.onCancel = onCancel
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollViewReader { proxy in
                List {
                    if let reference {
                        Section {
                            Button {
                                onSelectReference(reference)
                            } label: {
                                Label("Go to \(reference.reference.formattedReference)", systemImage: "arrow.right.circle.fill")
                            }
                        }
                    }

                    if isBrowsing {
                        ForEach(groups) { group in
                            Section {
                                ForEach(group.books) { book in
                                    bookRow(book)
                                }
                            } header: {
                                groupHeader(group)
                            }
                        }
                    } else {
                        Section {
                            ForEach(filteredBooks) { book in
                                bookRow(book)
                            }
                        }
                    }
                }
                .onAppear {
                    // Open near the book being read, rather than always at Genesis.
                    guard isBrowsing, let currentBookName else { return }
                    proxy.scrollTo(currentBookName, anchor: .center)
                }
                .pencilPopover(for: pencilTracker) { bookName, dismiss in
                    if let book = BibleData.book(named: bookName) {
                        PencilActionList(dismiss: dismiss) {
                            Button {
                                dismiss()
                                select(book)
                            } label: {
                                Label("Open \(book.name)", systemImage: "book")
                            }
                        }
                    }
                }
            }
            .searchable(text: $searchText, prompt: "Book or reference")
            .onSubmit(of: .search) {
                if let reference {
                    onSelectReference(reference)
                }
            }
            .navigationTitle("Choose a Book")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // Trailing, like the chapter grid's, so Cancel stays put between the two steps.
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cancel", action: onCancel)
                }
            }
            .navigationDestination(for: String.self) { bookName in
                if let book = BibleData.book(named: bookName), let onSelectChapter {
                    ReaderChapterPickerGrid(
                        book: book,
                        currentChapterNumber: bookName == currentBookName ? currentChapterNumber : nil,
                        onSelect: { chapter in onSelectChapter(book, chapter) }
                    )
                    .toolbar {
                        // Trailing, so it doesn't crowd the back button.
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Cancel", action: onCancel)
                        }
                    }
                }
            }
        }
    }

    /// Opens the book, or shows its chapters when the sheet chooses chapters.
    private func select(_ book: Book) {
        if onSelectChapter != nil {
            path.append(book.name)
        } else {
            onSelectBook(book)
        }
    }

    // MARK: - Rows

    private func bookRow(_ book: Book) -> some View {
        ReaderBookPickerRow(
            book: book,
            isCurrent: book.name == currentBookName,
            pencilTracker: pencilTracker,
            onSelect: { select(book) }
        )
        .id(book.name)
    }

    private func groupHeader(_ group: PickerGroup) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let testament = group.testamentLabel {
                Text(testament)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.accentColor)
                    .padding(.top, 6)
            }
            Text("\(group.group.title) (\(group.books.count))")
        }
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: - Grouping

    /// Nothing typed, so the whole list is shown, grouped.
    private var isBrowsing: Bool {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var groups: [PickerGroup] {
        var seenTestaments: Set<Testament> = []
        return BibleBookGroup.grouping(BibleData.books).map { entry in
            // The first group of each testament carries the testament's name.
            let isFirstInTestament = seenTestaments.insert(entry.group.testament).inserted
            let label = isFirstInTestament ? (entry.group.testament == .old ? "OLD TESTAMENT" : "NEW TESTAMENT") : nil
            return PickerGroup(group: entry.group, books: entry.books, testamentLabel: label)
        }
    }

    private struct PickerGroup: Identifiable {
        let group: BibleBookGroup
        let books: [Book]
        let testamentLabel: String?
        var id: BibleBookGroup { group }
    }

    private var reference: ResolvedReference? {
        BibleNavigationReference.resolve(searchText, in: BibleData.books)
    }

    private var filteredBooks: [Book] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return BibleData.books }
        if let reference { return [reference.book] }

        let names = BibleBookNameMatcher.suggestions(for: query, in: BibleData.books.map(\.name))
        return names.compactMap { name in BibleData.book(named: name) }
    }
}

private struct ReaderBookPickerRow: View {
    let book: Book
    let isCurrent: Bool
    let pencilTracker: PencilHoverTracker<String>
    let onSelect: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: onSelect) {
            HStack {
                Text(book.name)
                    .fontWeight(isCurrent ? .semibold : .regular)
                    .foregroundStyle(isCurrent ? Color.accentColor : .primary)
                Spacer(minLength: 0)
                if isCurrent {
                    Image(systemName: "checkmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 8)
            .contentShape(Rectangle())
            .background(
                Color.accentColor.opacity(isHovering ? 0.14 : 0),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
        }
        .buttonStyle(.plain)
        .pencilHover(book.name, in: pencilTracker)
        .onHover { isHovering = $0 }
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .accessibilityHint(isCurrent ? "The book you are reading" : "")
    }
}

/// A book's chapters as a grid of numbers, the chapter being read filled in.
private struct ReaderChapterPickerGrid: View {
    let book: Book
    let currentChapterNumber: Int?
    let onSelect: (Chapter) -> Void

    @ScaledMetric(relativeTo: .body) private var cellMinimumWidth: CGFloat = 56

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: cellMinimumWidth), spacing: 10)], spacing: 10) {
                    ForEach(book.chapters) { chapter in
                        cell(for: chapter)
                            .id(chapter.number)
                    }
                }
                .padding()
            }
            .onAppear {
                // Psalms has 150 chapters; open with the current one in view.
                if let currentChapterNumber {
                    proxy.scrollTo(currentChapterNumber, anchor: .center)
                }
            }
        }
        .navigationTitle(book.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func cell(for chapter: Chapter) -> some View {
        let isCurrent = chapter.number == currentChapterNumber
        return Button {
            onSelect(chapter)
        } label: {
            // The square cell sets the size and the number is laid over it, so three-digit
            // chapters are never truncated.
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    Text("\(chapter.number)")
                        .font(.body.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(isCurrent ? Color.white : Color.primary)
                        .padding(.horizontal, 2)
                }
                .background(
                    isCurrent ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.fill.tertiary),
                    in: .rect(cornerRadius: 12)
                )
                .contentShape(.rect(cornerRadius: 12))
                .hoverEffect(.highlight)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Chapter \(chapter.number)")
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .accessibilityHint(isCurrent ? "The chapter you are reading" : "")
    }
}
