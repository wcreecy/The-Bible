import SwiftUI
import TipKit
import UIKit

// Small pieces of reader chrome used by ReadingView: the display popover, the floating
// chapter arrows, the chapter slide-in values, the tips, the links to neighboring chapters,
// and the Chapter Insights sheet (shared with Focus Mode).

/// The values a new chapter animates from as it slides in.
struct ChapterSlide {
    var offset: CGFloat = 0
    var opacity: Double = 1
}

/// Text size and display choices. A popover stays open while the slider moves, which the
/// toolbar menu it replaces couldn't do.
struct ReaderDisplayOptions: View {
    @Binding var fontSize: Double
    @Binding var showsFullReferences: Bool

    private static let defaultFontSize = 17.0

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "textformat.size.smaller")
                    .accessibilityHidden(true)
                Slider(value: $fontSize, in: 12...30, step: 1) {
                    Text("Text Size")
                }
                .accessibilityValue(Text("\(Int(fontSize)) points"))
                Image(systemName: "textformat.size.larger")
                    .accessibilityHidden(true)
            }

            if fontSize != Self.defaultFontSize {
                Button("Reset Text Size") {
                    fontSize = Self.defaultFontSize
                }
            }

            Divider()

            Toggle("Full reference on each verse", isOn: $showsFullReferences)
        }
        .padding()
        .frame(minWidth: 300)
        .presentationCompactAdaptation(.popover)
    }
}

extension View {
    @ViewBuilder
    func readerCardWidth() -> some View {
        if UIDevice.current.userInterfaceIdiom == .phone {
            containerRelativeFrame(.horizontal)
        } else {
            self
        }
    }
}

/// Whether the reader's text is moving. A reference type, so writing it from the scroll
/// view doesn't invalidate the reader; only views that read it redraw.
@MainActor
@Observable
final class ReaderScrollActivity {
    var isScrolling = false
}

/// Small, semi-transparent chapter arrows in the bottom corners. They hide while scrolling and
/// fade a few seconds after it stops, since at rest they'd sit over the lines being read. They
/// come back whenever scrolling stops, and stay put for VoiceOver and Switch Control users.
struct ReaderChapterArrows: View {
    let scrollActivity: ReaderScrollActivity
    let onPrevious: () -> Void
    let onNext: () -> Void

    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControlEnabled
    @State private var isRestingLong = false

    private static let restingDelay: Duration = .seconds(3)

    var body: some View {
        let isScrolling = scrollActivity.isScrolling
        let alwaysShown = voiceOverEnabled || switchControlEnabled
        let isHidden = isScrolling || (isRestingLong && !alwaysShown)

        VStack {
            Spacer()
            HStack {
                arrow("chevron.left", label: "Previous chapter", action: onPrevious)
                    .padding(.leading, 12)

                Spacer()

                arrow("chevron.right", label: "Next chapter", action: onNext)
                    .padding(.trailing, 12)
            }
            .padding(.bottom, 10)
        }
        .opacity(isHidden ? 0 : 1)
        .allowsHitTesting(!isHidden)
        .animation(.easeInOut(duration: 0.2), value: isScrolling)
        .animation(.easeInOut(duration: 0.4), value: isRestingLong)
        // Restarts each time scrolling starts or stops; only a full quiet stretch hides them.
        .task(id: isScrolling) {
            isRestingLong = false
            guard !isScrolling else { return }
            try? await Task.sleep(for: Self.restingDelay)
            guard !Task.isCancelled else { return }
            isRestingLong = true
        }
    }

    private func arrow(_ systemImage: String, label: LocalizedStringResource, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.headline.weight(.bold))
                .foregroundStyle(.primary)
                .frame(width: 44, height: 44) // hit target
                .background(.ultraThinMaterial, in: Circle())
                .opacity(0.7)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }
}

/// The reader's contextual tips, shown above the text while tips are turned on. Only one
/// shows at a time, so the chapter isn't pushed down by a stack of them: the next shows once
/// the current one is dismissed or its feature is used.
struct ReaderTips: View {
    /// Whether the translation control sits in the toolbar rather than the "…" menu.
    let usesFullToolbar: Bool
    /// Opens Verse by Verse, from its tip's button.
    let onReadVerseByVerse: () -> Void
    @State private var showsTranslationPicker = false
    @State private var tips: TipGroup

    init(usesFullToolbar: Bool, onReadVerseByVerse: @escaping () -> Void) {
        self.usesFullToolbar = usesFullToolbar
        self.onReadVerseByVerse = onReadVerseByVerse
        // The translation tip is only useful when there's more than one translation.
        // Verse by Verse comes last: it waits for a few chapters, after the basics.
        _tips = State(initialValue: BibleTranslation.available.count > 1
            ? TipGroup(.ordered) {
                ReaderTranslationsTip()
                ReaderShortcutsTip()
                ReaderStatusIconsTip()
                VerseByVerseTip()
            }
            : TipGroup(.ordered) {
                ReaderShortcutsTip()
                ReaderStatusIconsTip()
                VerseByVerseTip()
            })
    }

    var body: some View {
        if let tip = tips.currentTip {
            tipView(tip)
                .padding(.bottom, 12)
                .sheet(isPresented: $showsTranslationPicker) {
                    NavigationStack {
                        Form { TranslationSettingsPicker() }
                            .navigationTitle("Translation")
                            .toolbar {
                                ToolbarItem(placement: .confirmationAction) {
                                    Button("Done") { showsTranslationPicker = false }
                                }
                            }
                    }
                }

            Divider()
        }
    }

    @ViewBuilder
    private func tipView(_ tip: any Tip) -> some View {
        if tip is ReaderTranslationsTip {
            // A fresh instance so the message follows the current toolbar layout.
            TipView(ReaderTranslationsTip(usesFullToolbar: usesFullToolbar)) { _ in
                showsTranslationPicker = true
            }
        } else if tip is VerseByVerseTip {
            TipView(tip) { _ in onReadVerseByVerse() }
        } else {
            TipView(tip)
        }
    }
}

/// The KJV's subscription after a letter's last verse ("Written to the Hebrews from Italy, by
/// Timothy."), set apart from the verse in small italics, as printed Bibles do.
struct ReaderBookSubscription: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.footnote)
            .italic()
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel("Note after the letter: \(text)")
    }
}

/// Quiet links to the chapters either side, named so it's clear where each goes.
struct ReaderChapterLinks: View {
    let previousTitle: String?
    let nextTitle: String?
    /// Called with `true` for the next chapter, `false` for the previous one.
    let onSelect: (_ forward: Bool) -> Void

    var body: some View {
        HStack(spacing: 12) {
            if let previousTitle {
                link(title: previousTitle, forward: false)
            }
            Spacer(minLength: 0)
            if let nextTitle {
                link(title: nextTitle, forward: true)
            }
        }
    }

    private func link(title: String, forward: Bool) -> some View {
        Button {
            onSelect(forward)
        } label: {
            HStack(spacing: 4) {
                if !forward {
                    Image(systemName: "chevron.left")
                        .font(.caption.weight(.semibold))
                        .accessibilityHidden(true)
                }
                Text(title)
                if forward {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .accessibilityHidden(true)
                }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(forward ? "Continue to \(title)" : "Back to \(title)")
        .accessibilityHint(forward ? "Opens the next chapter" : "Opens the previous chapter")
    }
}

/// Chapter Insights for the chapter open in the reader or Focus Mode, with a Done button.
struct ReaderChapterInsightsSheet: View {
    let bookName: String
    let chapterNumber: Int
    let dismissal: StudySheetDismissal

    var body: some View {
        NavigationStack {
            ChapterInsightsView(
                bookName: bookName,
                chapterNumber: chapterNumber,
                openedFromReader: true
            )
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismissal.dismiss()
                    }
                }
            }
        }
        .environment(\.studySheetDismissal, dismissal)
    }
}
