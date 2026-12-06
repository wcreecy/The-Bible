import SwiftData
import SwiftUI

/// A saved verse's place in flashcards, beside it in Saved Verses: its stage once practiced,
/// or Skipped. New verses show nothing, so an unpracticed list stays quiet.
struct FlashcardStageBadge: View {
    let favorite: Favorite

    private var label: (text: LocalizedStringResource, color: Color)? {
        if favorite.memorySkipped { return ("Skipped", .secondary) }
        switch FlashcardScheduler.stage(of: favorite.memory) {
        case .new: return nil
        case .learning: return ("Learning", .orange)
        case .familiar: return ("Familiar", .blue)
        case .memorized: return ("Memorized", .green)
        }
    }

    var body: some View {
        if let label {
            Text(label.text)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(label.color)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(label.color.opacity(0.12), in: .capsule)
                .accessibilityLabel(Text("Flashcards: \(Text(label.text))"))
        }
    }
}

/// The Flashcards submenu in a saved verse's menu: mark it memorized, start it over, or leave
/// it out of flashcards.
struct FlashcardVerseMenu: View {
    let favorite: Favorite

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        Menu {
            if favorite.memorySkipped {
                Button("Include in Flashcards", systemImage: "rectangle.on.rectangle.angled") {
                    change { $0.memorySkipped = false }
                }
            } else {
                if FlashcardScheduler.stage(of: favorite.memory) != .memorized {
                    Button("Mark as Memorized", systemImage: "checkmark.seal") {
                        change { $0.memory = FlashcardScheduler.markedMemorized($0.memory) }
                    }
                }
                if !favorite.memory.isNew {
                    Button("Reset Progress", systemImage: "arrow.counterclockwise") {
                        change { $0.memory = .new }
                    }
                }
                Button("Skip in Flashcards", systemImage: "eye.slash") {
                    change { $0.memorySkipped = true }
                }
            }
        } label: {
            Label("Flashcards", systemImage: "rectangle.on.rectangle.angled")
        }
    }

    private func change(_ update: (Favorite) -> Void) {
        update(favorite)
        modelContext.saveLoggingErrors()
        Haptics.selection()
    }
}
