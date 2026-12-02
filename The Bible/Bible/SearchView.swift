import SwiftUI

struct SearchView: View {
    /// Searched for as soon as the page opens, such as a word chosen in the Word Study guide.
    var initialQuery = ""

    @State private var model = BibleSearchModel()
    @FocusState private var isSearchFieldFocused: Bool
    @AppStorage(AppStorageKey.contextualTipsEnabled) private var contextualTipsEnabled = false

    // Specific book picker state
    @State private var showBookPicker: Bool = false
    @State private var bookQuery: String = ""
    @State private var previewedPassage: PassageReference?

    // Books for the popover list (filtered by bookQuery)
    private var filteredBooksForPicker: [Book] {
        let q = bookQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return BibleData.books }
        return BibleData.books.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    // MARK: - Body
    var body: some View {
        VStack(spacing: 0) {
            if contextualTipsEnabled {
                ContextualTipView(
                    id: "search.references",
                    title: "Search words, topics, or references",
                    message: "Search for words such as love or faith, named topics such as the Lord's Prayer, or a reference such as John 3:16. Use the scope controls to narrow the results.",
                    systemImage: "magnifyingglass",
                    actionTitle: "Try John 3:16",
                    action: {
                        model.query = "John 3:16"
                        isSearchFieldFocused = false
                    }
                )
                .padding(.horizontal)
                .padding(.vertical, 12)
            }

            prominentSearchField

            // Scope controls below the search field
            scopeControls

            BibleSearchResultsView(model: model, onOpen: openInBibleTab)
        }
        .tabBarContentClearance()
        .background(AppBackgroundView(tab: .bible))
        .navigationTitle("Search")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if !initialQuery.isEmpty && model.query.isEmpty {
                // Show the results rather than raising the keyboard over them.
                model.query = initialQuery
            } else {
                isSearchFieldFocused = true
            }
        }
        .sheet(item: $previewedPassage) { reference in
            ScripturePassageSheet(reference: reference)
        }
        // Popover for selecting a specific book (searchable & scrollable)
        .popover(isPresented: $showBookPicker, arrowEdge: .top) {
            VStack(spacing: 0) {
                HStack {
                    Text("Select a Book")
                        .font(.headline)
                    Spacer()
                    Button {
                        showBookPicker = false
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                            .imageScale(.large)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close")
                }
                .padding()

                // Search field for filtering books
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Search books", text: $bookQuery)
                        .textFieldStyle(.plain)
                        .autocorrectionDisabled(true)
                        .textInputAutocapitalization(.sentences)
                    if !bookQuery.isEmpty {
                        Button {
                            bookQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear")
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 8)

                Divider()

                List(filteredBooksForPicker, id: \.name) { book in
                    Button {
                        model.scopeBook = book
                        showBookPicker = false
                    } label: {
                        HStack {
                            Text(book.name)
                            if model.scopeBook?.name == book.name {
                                Spacer()
                                Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(minWidth: 320, minHeight: 420)
        }
    }

    private var prominentSearchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)

            TextField("Search words, topics, or a reference", text: $model.query)
                .focused($isSearchFieldFocused)
                .textInputAutocapitalization(.sentences)
                .autocorrectionDisabled(true)
                .submitLabel(.search)
                .onSubmit(submitSearch)

            if !model.query.isEmpty {
                Button {
                    model.query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .accessibilityLabel("Clear search")
            }
        }
        .font(.body)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(0.35), lineWidth: 1)
        }
        .padding(.horizontal)
        .padding(.top, 12)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Bible search")
    }

    // MARK: - Scope Controls
    @ViewBuilder
    private var scopeControls: some View {
        // Segmented control for scope + conditional specific-book selector
        VStack(spacing: 8) {
            Picker("Scope", selection: $model.scope) {
                ForEach(BibleSearchScope.allCases) { s in
                    Text(s.rawValue).tag(s)
                }
            }
            .pickerStyle(.segmented)
            .padding([.horizontal, .top])

            HStack {
                Text(model.statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal)

            if model.scope == .book {
                HStack(spacing: 12) {
                    // Button that shows current selection and opens the dropdown
                    Button {
                        showBookPicker = true
                    } label: {
                        HStack {
                            Image(systemName: "book")
                            Text(model.scopeBook?.name ?? "Choose a Book")
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.down")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 10)
                        .padding(.horizontal, 12)
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    // Quick clear if a book is selected
                    if model.scopeBook != nil {
                        Button {
                            model.scopeBook = nil
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                                .imageScale(.large)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear selected book")
                    }
                }
                .padding(.horizontal)
                .transition(.opacity)
            }
        }
        .animation(.easeInOut, value: model.scope)
    }

    // MARK: - Open in Bible Tab
    private func openInBibleTab(_ item: SearchResult) {
        ContextualTipView.complete("search.references")
        isSearchFieldFocused = false
        Task { @MainActor in
            // Release the search field before replacing Home's navigation
            // hierarchy with the Bible tab.
            await Task.yield()
            AppRouter.shared.openBibleReference(
                book: item.bookName,
                chapter: item.chapterNumber,
                verse: item.verseNumber
            )
        }
    }

    private func submitSearch() {
        model.saveRecentSearch()
        if let directResult = model.directReferenceResult() {
            openInBibleTab(directResult)
        } else if let term = model.termMatches.first,
                  BibleTermMatcher.isExactMatch(term, for: model.trimmedQuery) {
            previewedPassage = term.primaryPassage
        }
    }
}

#Preview {
    NavigationStack { SearchView() }
}
