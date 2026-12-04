import SwiftUI
import SwiftData
import UIKit
import Foundation

// Editing the Home layout, and navigating from Home to other screens.
extension HomeView {
    // MARK: - Edit Home

    func showEditHomeOnboardingCue() {
        editHomeCueCircleProgress = 0
        editHomeCueArrowProgress = 0
        isEditHomeCueDismissalEnabled = false
        showsEditHomeOnboardingCue = true

        Task { @MainActor in
            await Task.yield()
            withAnimation(.easeOut(duration: 0.8)) {
                editHomeCueCircleProgress = 1
            }

            try? await Task.sleep(for: .milliseconds(850))
            guard showsEditHomeOnboardingCue else { return }
            isEditHomeCueDismissalEnabled = true
            withAnimation(.easeOut(duration: 0.65)) {
                editHomeCueArrowProgress = 1
            }
        }
    }

    func dismissEditHomeOnboardingCue(force: Bool = false) {
        guard showsEditHomeOnboardingCue, force || isEditHomeCueDismissalEnabled else { return }
        withAnimation(.easeOut(duration: 0.15)) {
            showsEditHomeOnboardingCue = false
        }
    }

    func beginEditingHomeLayout() {
        withAnimation(.snappy) {
            isEditingLayout = true
        }
        dismissEditHomeOnboardingCue(force: true)
    }

    /// Applies a column change from Edit Home and keeps the narrow-width order in step.
    func updateColumns(_ change: (inout HomeColumnLayout) -> Void) {
        withAnimation(.snappy) {
            layout.updateColumns(change)
        }
        Haptics.selection()
    }

    func toggleCardHidden(_ id: HomeCardID) {
        withAnimation(.snappy) {
            layout.toggleHidden(id)
        }
        Haptics.selection()
    }

    /// Hides a card from its own controls (such as the Welcome card's Hide); Customize Home can show it again.
    func hideCard(_ id: HomeCardID) {
        guard !layout.hidden.contains(id) else { return }
        toggleCardHidden(id)
    }

    // MARK: - Navigation

    func handleOpenPendingVerse() {
        guard let shared = sharedDefaults else { return }
        guard let book = shared.string(forKey: "pendingOpenBook"),
              let chapter = shared.value(forKey: "pendingOpenChapter") as? Int,
              let verse = shared.value(forKey: "pendingOpenVerse") as? Int else { return }
        shared.removeObject(forKey: "pendingOpenBook")
        shared.removeObject(forKey: "pendingOpenChapter")
        shared.removeObject(forKey: "pendingOpenVerse")

        let books = bibleStore.isReady ? bibleStore.books : []
        guard let b = books.first(where: { $0.name == book }),
              let c = b.chapters.first(where: { $0.number == chapter }) else { return }
        coordinator.push(.reader(book: b, chapter: c, startVerse: verse))
    }

    func openInBibleTab(_ verse: HomeVerseRef) {
        openBibleReference(book: verse.bookName, chapter: verse.chapterNumber, verse: verse.verseNumber)
    }

    func openBibleReference(book: String, chapter: Int, verse: Int) {
        AppRouter.shared.openBibleReference(book: book, chapter: chapter, verse: verse)
    }

    func openReadingStats() {
        AppRouter.shared.open(.stats(.reading))
    }

    func switchTo(_ tab: AppTab) {
        AppRouter.shared.open(.tab(tab))
    }

    func openContinueReading() {
        if let destination = continueReadingTarget?.destination {
            openBibleReference(book: destination.bookName, chapter: destination.chapterNumber, verse: destination.verseNumber)
        } else {
            openBibleReference(book: "Genesis", chapter: 1, verse: 1)
        }
    }
}
