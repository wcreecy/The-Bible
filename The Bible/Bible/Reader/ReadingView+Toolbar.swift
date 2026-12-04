import SwiftUI
import SwiftData
import UIKit
import WidgetKit

// The reader's toolbar, and the sheets and covers it presents.
extension ReadingView {
    // MARK: - Toolbar

    private var readerWithToolbar: some View {
        content
            .environment(\.font, nil)
            .navigationTitle("\(viewModel.currentBook.name) \(viewModel.currentChapter.number)")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(onNavigateBack != nil)
            .toolbar { readerToolbar }
    }

    @ToolbarContentBuilder
    private var readerToolbar: some ToolbarContent {
        // Left of the title: getting back, and how the text looks.
        ToolbarItemGroup(placement: .topBarLeading) {
            if let onNavigateBack {
                Button {
                    onNavigateBack(viewModel.currentBook)
                } label: {
                    Image(systemName: "chevron.backward")
                }
                .accessibilityLabel("Back to chapters")
            }

            // In the full toolbar, Search joins the other actions on the right.
            if !usesFullToolbar {
                searchButton
            }
        }

        if usesFullToolbar {
            // Sets Back apart from the display controls; with no Back button there's nothing to separate.
            if onNavigateBack != nil {
                ToolbarSpacer(.fixed, placement: .topBarLeading)
            }

            ToolbarItemGroup(placement: .topBarLeading) {
                TranslationToolbarMenu()

                Button {
                    isDisplayOptionsPresented = true
                } label: {
                    Image(systemName: "textformat.size")
                }
                .accessibilityLabel("Text Size and Display")
                .popover(isPresented: $isDisplayOptionsPresented) {
                    displayOptions
                }
            }
        }

        // Right of the title: actions, with Focus Mode outermost.
        ToolbarItemGroup(placement: .topBarTrailing) {
            if usesFullToolbar {
                fullToolbarActions
            } else {
                readerOptionsMenu
            }
        }

        ToolbarItem(placement: .principal) {
            titleButton
        }
    }

    @ViewBuilder
    private var fullToolbarActions: some View {
        searchButton

        Button {
            chapterInsightsDismissal.isPresented = true
        } label: {
            Image(systemName: "lightbulb")
        }
        .accessibilityLabel("Study this chapter")
        .accessibilityHint("Opens insights for \(viewModel.currentBook.name) \(viewModel.currentChapter.number)")

        Button {
            presentFocusMode()
        } label: {
            Image(systemName: "arrow.up.left.and.arrow.down.right")
        }
        .accessibilityLabel("Read Verse by Verse")
        .accessibilityHint("Shows one verse at a time, with nothing else on screen")
    }

    private var readerOptionsMenu: some View {
        Menu {
            Button {
                isDisplayOptionsPresented = true
            } label: {
                Label("Text Size & Display", systemImage: "textformat.size")
            }

            TranslationMenuSection()

            Divider()

            Button {
                chapterInsightsDismissal.isPresented = true
            } label: {
                Label("Chapter Insights", systemImage: "lightbulb")
            }

            Button {
                presentFocusMode()
            } label: {
                Label("Read Verse by Verse", systemImage: "arrow.up.left.and.arrow.down.right")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .popover(isPresented: $isDisplayOptionsPresented) {
            displayOptions
        }
        .accessibilityLabel("Reader Options")
        .accessibilityHint("Read verse by verse, change text size or translation, or open chapter insights")
    }

    private var titleButton: some View {
        Button {
            let h = UIImpactFeedbackGenerator(style: .light)
            h.impactOccurred()
            isBookPickerPresented = true
        } label: {
            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    Text("\(viewModel.currentBook.name) \(viewModel.currentChapter.number)")
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    // Shows that the title opens the book picker.
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }

                // The translation picker is in the "…" menu in narrow windows, so name it here.
                if !usesFullToolbar {
                    Text(BibleStore.shared.translation.abbreviation)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Choose a book")
        .accessibilityHint("Shows the list of Bible books")
    }

    // MARK: - Presentations

    var readerWithPresentations: some View {
        @Bindable var chapterInsightsDismissal = chapterInsightsDismissal

        return readerWithToolbar
            .sheet(isPresented: $isBookPickerPresented) { bookPickerSheet }
            .appToast(
                isPresented: $showFavoriteToast,
                symbol: favoriteToastSymbol,
                text: favoriteToastText,
                tint: favoriteToastTint
            )
            .persistenceFailureAlert(failure: $persistenceFailure)
            .fullScreenCover(isPresented: $isFocusModePresented) {
                focusReadingCover
                    .onAppear {
                        focusModeDidAppear?()
                    }
            }
            .sheet(item: $noteEditorVerse) { verse in
                // Opened from a verse's note marker; same editor as the verse menu.
                NavigationStack {
                    VerseNoteEditorView(
                        verse: VerseActionReference(
                            bookName: viewModel.currentBook.name,
                            chapterNumber: viewModel.currentChapter.number,
                            verseNumber: verse.number,
                            verseText: verse.text
                        ),
                        existingNote: note(for: verse.number)
                    )
                }
            }
            .sheet(isPresented: $chapterInsightsDismissal.isPresented) {
                ReaderChapterInsightsSheet(
                    bookName: viewModel.currentBook.name,
                    chapterNumber: viewModel.currentChapter.number,
                    dismissal: chapterInsightsDismissal
                )
            }
            .sheet(item: $crossReferenceVerse) { verse in
                crossReferencesSheet(for: verse)
            }
    }

    private var focusReadingCover: some View {
        FocusReadingView(
            initialLocation: FocusVerseLocation(
                bookName: viewModel.currentBook.name,
                chapterNumber: viewModel.currentChapter.number,
                // The verse on screen, not the last one tapped.
                verseNumber: viewModel.visibleVerseNumber
            ),
            onLocationChange: { location in
                viewModel.noteFocusLocation(location)
                ReadingPositionStore.shared.record(
                    bookName: location.bookName,
                    chapter: location.chapterNumber,
                    verse: location.verseNumber
                )
            },
            onVisibleVerseChange: { location in
                viewModel.focusVisibleVerseChanged(location)
            },
            onExit: {
                isFocusModePresented = false
            }
        )
    }

    private func crossReferencesSheet(for verse: Verse) -> some View {
        NavigationStack {
            ChapterCrossReferencesView(
                bookName: viewModel.currentBook.name,
                chapterNumber: viewModel.currentChapter.number,
                relatedVerses: chapterRelatedVerses.filter { $0.sourceVerse == verse.number }
            )
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") {
                        crossReferenceVerse = nil
                    }
                }

                ToolbarItem(placement: .primaryAction) {
                    NavigationLink("All") {
                        ChapterCrossReferencesView(
                            bookName: viewModel.currentBook.name,
                            chapterNumber: viewModel.currentChapter.number,
                            relatedVerses: chapterRelatedVerses
                        )
                    }
                }
            }
        }
    }

    private var bookPickerSheet: some View {
        ReaderBookPickerSheet(
            searchText: $bookPickerSearchText,
            currentBookName: viewModel.currentBook.name,
            onSelectBook: { book in open(book: book) },
            onSelectReference: { reference in open(reference: reference) },
            onCancel: { isBookPickerPresented = false }
        )
    }
}
