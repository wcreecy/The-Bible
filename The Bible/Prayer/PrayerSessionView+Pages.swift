import SwiftUI

// The scrolling pages: welcome, one per topic, and the closing.
extension PrayerSessionView {
    // MARK: Pages

    var pagesView: some View {
        ScrollViewReader { proxy in
        ScrollView(.vertical) {
            // Not lazy: snapping needs every page's height, and a session has few pages.
            VStack(spacing: 0) {
                ForEach(pages) { page in
                    VStack(alignment: .leading, spacing: 28) {
                        pageContent(page)
                        pageNavigation(for: page, proxy: proxy)
                    }
                        .padding(.horizontal, 28)
                        // Clear of the top bar, so a page taller than the screen doesn't start
                        // under its buttons.
                        .padding(.top, max(96, topBarBottom + 20))
                        .padding(.bottom, 56)
                        .frame(maxWidth: 640, alignment: .leading)
                        .frame(maxWidth: .infinity)
                        // At least a screen tall; long notes or passages make a page taller.
                        .frame(minHeight: pageHeight, alignment: .center)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                            pageHeights[page.id] = height
                        }
                        .id(page.id)
                }
            }
            .scrollTargetLayout()
            // Pages are sized from the screen's height, so wait until it's known.
            .opacity(pageHeight > 0 ? 1 : 0)
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(PrayerPageSnapping(pages: PrayerPageSnapper.pages(
            heights: pages.map { pageHeights[$0.id] ?? pageHeight }
        )))
        .scrollPosition(id: $currentPage, anchor: .center)
        .ignoresSafeArea()
        // Content fades out as it passes under the top buttons, so they stay readable over
        // moving text. A page at rest starts below the fade, so nothing is dimmed.
        .mask(alignment: .top) {
            VStack(spacing: 0) {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.4),
                        .init(color: .black, location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: topBarBottom + 14)
                Rectangle()
            }
            .ignoresSafeArea()
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
            pageHeight = height
            // A reopened session goes straight back to the page it was left on.
            if height > 0, let page = pendingScrollPage {
                pendingScrollPage = nil
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { currentPage = page }
            }
        }
        }
    }

    func pageNavigation(for page: Page, proxy: ScrollViewProxy) -> some View {
        let pageIDs = pages.map(\.id)
        let index = pageIDs.firstIndex(of: page.id) ?? 0
        return HStack {
            if index > 0 {
                Button {
                    withAnimation { proxy.scrollTo(pageIDs[index - 1], anchor: .top) }
                } label: {
                    // Topic pages carry three buttons; on narrower phones drop
                    // to the chevron alone rather than wrapping the title.
                    ViewThatFits(in: .horizontal) {
                        Label("Previous", systemImage: "chevron.up")
                        Label("Previous", systemImage: "chevron.up")
                            .labelStyle(.iconOnly)
                    }
                }
            }
            Spacer()
            if index + 1 < pageIDs.count {
                if case .topic(let topic, _) = page {
                    Button("Skip") {
                        withAnimation { proxy.scrollTo(pageIDs[index + 1], anchor: .top) }
                    }
                    .accessibilityIdentifier("prayerSessionSkipButton")
                    Button("Prayed · Next") {
                        markPrayed(topic) {
                            withAnimation { proxy.scrollTo(pageIDs[index + 1], anchor: .top) }
                        }
                    }
                    .accessibilityIdentifier("prayerSessionPrayedNextButton")
                } else {
                    Button {
                        withAnimation { proxy.scrollTo(pageIDs[index + 1], anchor: .top) }
                    } label: {
                        Label("Next", systemImage: "chevron.down")
                    }
                }
            }
        }
        .font(.footnote.weight(.medium))
        .lineLimit(1)
        .buttonStyle(.glass)
        .controlSize(.regular)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    func pageContent(_ page: Page) -> some View {
        switch page {
        case .welcome:
            welcomePage
        case .topic(let topic, let index):
            topicPage(topic, index: index)
        case .closing:
            closingPage
        }
    }

    var welcomePage: some View {
        let opening = catalog.welcome(on: progress.startedAt)
        return VStack(alignment: .leading, spacing: 28) {
            eyebrow("Welcome")
            Text(opening?.line ?? "This is your time to be still.")
                .font(.largeTitle.bold())
                .fixedSize(horizontal: false, vertical: true)
            if let reference = opening?.reference {
                verseBlock(reference)
            }
            Label(
                progress.topics.count == 1 ? "1 topic · scroll to begin" : "\(progress.topics.count) topics · scroll to begin",
                systemImage: "chevron.down"
            )
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.white.opacity(0.6))
            .padding(.top, 12)
        }
    }

    func topicPage(_ topic: PrayerTopic, index: Int) -> some View {
        let category = catalog.effectiveCategory(category: topic.category, title: topic.title, notes: topic.notes)
        let reference = progress.verses[topic.identifier]
        let listName = topic.list?.name ?? "Prayer"

        return VStack(alignment: .leading, spacing: 24) {
            eyebrow("\(listName) · \(index + 1) of \(progress.topics.count)")

            Text(topic.title)
                .font(.largeTitle.bold())
                .fixedSize(horizontal: false, vertical: true)

            // The person's notes are what they came to pray through, so they lead the page and
            // the category's prompt becomes a quiet suggestion. Without notes, the prompt is
            // the only guidance, so it stays large.
            let hasNotes = !PrayerNotePoints.groups(from: topic.notes).isEmpty
            if let prompt = catalog.prompt(for: category) {
                Text(prompt)
                    .font(hasNotes ? .callout : .title3.weight(.semibold))
                    .foregroundStyle(.white.opacity(hasNotes ? 0.65 : 0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }

            if hasNotes {
                PrayerNotePointsView(notes: topic.notes)
            }

            if let reference {
                verseBlock(reference)
            }

            statusBadges(for: topic)
        }
        .accessibilityElement(children: .contain)
    }

    var closingPage: some View {
        VStack(alignment: .leading, spacing: 28) {
            eyebrow("Closing")
            if let reference = catalog.closingReference(on: progress.startedAt) {
                verseBlock(reference, isLarge: true)
            }
            Button {
                Haptics.success()
                finish()
            } label: {
                Text("Amen")
                    .font(.title3.bold())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .padding(.top, 8)
            .accessibilityIdentifier("prayerSessionAmenButton")
        }
    }

    func eyebrow(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.bold))
            .textCase(.uppercase)
            .tracking(2)
            .foregroundStyle(.white.opacity(0.7))
    }

    @ViewBuilder
    func verseBlock(_ reference: String, isLarge: Bool = false) -> some View {
        if let passage = PrayerPassageText.passage(for: reference, in: books) {
            VStack(alignment: .leading, spacing: 10) {
                Text("\u{201C}\(passage.text)\u{201D}")
                    .font(isLarge ? .title.weight(.semibold) : .title3.italic())
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    if let parsed = PassageReferenceParser.parse(reference) {
                        readInContext(parsed)
                    }
                } label: {
                    Text("\(passage.reference) \(BibleRepository.shared.activeTranslation.abbreviation)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.7))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the verse in verse by verse")
            }
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder
    func statusBadges(for topic: PrayerTopic) -> some View {
        let isAnswered = progress.isAnswered(topic)
        let isPrayed = progress.isPrayed(topic)
        // Keep the row's room from the start, so marking a topic prayed doesn't
        // make the page taller. A page that grew past the screen would snap differently when
        // scrolled back to.
        ZStack(alignment: .leading) {
            badge("Prayed", systemImage: "checkmark")
                .hidden()
                .accessibilityHidden(true)
            let reason = inclusionBadge(for: topic, isPrayed: isPrayed)
            if isAnswered || isPrayed || reason != nil {
                HStack(spacing: 8) {
                    if let reason, !isAnswered {
                        badge(reason.title, systemImage: reason.systemImage)
                    }
                    if isAnswered {
                        badge("Answered", systemImage: "checkmark.seal.fill", tint: .green)
                    } else if isPrayed {
                        badge("Prayed", systemImage: "checkmark")
                    }
                }
                .transition(.opacity)
            }
        }
    }

    /// Why the topic is in this session, when it's more than its turn coming up.
    func inclusionBadge(for topic: PrayerTopic, isPrayed: Bool) -> (title: String, systemImage: String)? {
        if topic.isPinned { return ("Every Time", "pin.fill") }
        if topic.archivesWhenPrayed { return ("Then Archive", "1.circle.fill") }
        // Praying for a Pray Once topic archived it.
        if isPrayed && topic.isArchived { return ("Archived", "archivebox.fill") }
        if topic.isForNextSession { return ("Next Time", "bookmark.fill") }
        let calendar = Calendar.current
        if topic.isPrayerDay(progress.startedAt, calendar: calendar),
           let day = topic.prayerMonthly?.summary(calendar: calendar)
                ?? PrayerWeekdayPicker.summary(of: [calendar.component(.weekday, from: progress.startedAt)], calendar: calendar) {
            return (day, "repeat")
        }
        return nil
    }

    func badge(_ title: String, systemImage: String, tint: Color = .white) -> some View {
        Label(title, systemImage: systemImage)
            .font(.caption.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.white.opacity(0.12), in: Capsule())
    }
}
