import SwiftUI
import SwiftData
import UIKit
import WidgetKit

// The chapter itself: its verses, markers, and the chrome around them.
extension ReadingView {
    // MARK: - Content

    @ViewBuilder
    var content: some View {
        ZStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    // Scroll target for opening a chapter at its start; see `chapterTopID`.
                    Color.clear
                        .frame(height: 0)
                        .id(viewModel.chapterTopID)

                    ReaderTips(usesFullToolbar: usesFullToolbar) {
                        presentFocusMode()
                    }

                    // Opened from a reading plan: where this chapter falls in the day.
                    ReadingPlanReaderPill(
                        bookName: viewModel.currentBook.name,
                        chapterNumber: viewModel.currentChapter.number
                    )

                    ReadingChapterVerseList(
                        bookName: viewModel.currentBook.name,
                        chapterNumber: viewModel.currentChapter.number,
                        viewModel: viewModel,
                        pinnedStore: pinnedStore,
                        crossReferences: chapterRelatedVerses,
                        readVerseNumbers: showsReadProgress && seenVerseLocation == verseLocationKey
                            ? seenVerseNumbers
                            : [],
                        showsReadProgress: showsReadProgress,
                        readerFontSize: readerFontSize,
                        showsFullReferences: showsFullReferences,
                        onOpenNote: { verse in
                            ReaderStatusIconsTip().complete()
                            noteEditorVerse = verse
                        },
                        onOpenCrossReferences: { verse in
                            ReaderStatusIconsTip().complete()
                            crossReferenceVerse = verse
                        },
                        onVerseActionFeedback: handleVerseActionFeedback,
                        planReadingEndVerse: ReadingPlanStore.shared.sessionContext(
                            atBook: viewModel.currentBook.name,
                            chapter: viewModel.currentChapter.number
                        )?.endsAfterVerse
                    )

                    // After a letter's last verse, the KJV's note on where it was written.
                    if let subscription = viewModel.currentBook.subscription,
                       viewModel.currentChapter.number == viewModel.currentBook.chapters.last?.number {
                        ReaderBookSubscription(text: subscription)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 16)
                    }

                    // Opened from a reading plan: the way to the plan's next reading, when the
                    // reading runs to the end of the chapter.
                    ReadingPlanReaderPanel(
                        bookName: viewModel.currentBook.name,
                        chapterNumber: viewModel.currentChapter.number
                    )

                    // The way forward at the end of a chapter, without a swipe or the small arrows.
                    if viewModel.previousChapterTitle != nil || viewModel.nextChapterTitle != nil {
                        ReaderChapterLinks(
                            previousTitle: viewModel.previousChapterTitle,
                            nextTitle: viewModel.nextChapterTitle,
                            onSelect: { forward in changeChapter(forward: forward) }
                        )
                        .padding(.top, 8)
                    }
                }
                // Lets an opening verse menu push the text below it down smoothly.
                .animation(.easeInOut(duration: 0.2), value: viewModel.menuVerse)
                .padding(AppDesignMetrics.cardPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .heroCardSurface()
                .padding(.horizontal, 16)
                .padding(.vertical)
                // On iPhone, pin the content to the scroll view's visible width. `scrollPosition`'s
                // `.top` anchor also targets the horizontal center, so a stale measurement during
                // a navigation transition could otherwise leave the card shifted sideways. On iPad,
                // the reader lives in a NavigationSplitView detail column; sizing relative to its
                // outer container can extend the card beneath the Books column.
                .readerCardWidth()
                .scrollTargetLayout()
                .onChange(of: viewModel.currentChapterIndex) { _, _ in
                    refreshSeenVerses()
                }
                .onChange(of: viewModel.currentBook.name) { _, _ in
                    refreshSeenVerses()
                }
                .onAppear {
                    viewModel.markActivity()
                }
                .onTapGesture {
                    if viewModel.menuVerse != nil { viewModel.menuVerse = nil }
                    viewModel.markActivity()
                }
            }
            .scrollPosition(id: $viewModel.topVisibleVerseID, anchor: .top)
            .tabBarContentClearance()
            .onScrollPhaseChange { _, phase in
                scrollActivity.isScrolling = phase != .idle
            }
            // A new chapter slides in from the side it was swiped toward.
            .keyframeAnimator(initialValue: ChapterSlide(), trigger: chapterSlideTrigger) { view, slide in
                view
                    .offset(x: slide.offset)
                    .opacity(slide.opacity)
            } keyframes: { _ in
                KeyframeTrack(\.offset) {
                    LinearKeyframe(reduceMotion ? 0 : 36 * chapterSlideDirection, duration: 0.01)
                    CubicKeyframe(0, duration: 0.25)
                }
                KeyframeTrack(\.opacity) {
                    LinearKeyframe(0, duration: 0.01)
                    CubicKeyframe(1, duration: 0.25)
                }
            }
            // Hidden while a verse deep in the chapter is being scrolled to, and while Focus
            // Mode opens over the reader.
            .opacity(isInitialPositionReady && !hidesReaderForFocusMode ? 1 : 0)
            .animation(.easeOut(duration: 0.15), value: isInitialPositionReady)

            // Bottom corner navigation arrows overlay
            ReaderChapterArrows(
                scrollActivity: scrollActivity,
                onPrevious: { changeChapter(forward: false) },
                onNext: { changeChapter(forward: true) }
            )
        }
        .background(AppBackgroundView(tab: .bible))
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 5, coordinateSpace: .local)
                .onChanged { _ in
                    ReadingTimeTracker.shared.resume()
                    viewModel.markActivity()
                }
                .onEnded { value in
                    let horizontal = value.translation.width
                    let vertical = value.translation.height
                    // A clearly sideways swipe; a diagonal scroll shouldn't change chapters.
                    if abs(horizontal) > 80 && abs(horizontal) > abs(vertical) * 2 {
                        changeChapter(forward: horizontal < 0)
                    }
                    viewModel.markActivity()
                }
        )
    }
}
