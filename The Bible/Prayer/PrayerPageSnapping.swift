import SwiftUI

/// Where the prayer screen's vertical scroll comes to rest.
///
/// Every page is at least one screen tall. A page that fits snaps into full view, one page per
/// swipe. A taller page (long notes, a whole Psalm) scrolls freely between its top and its
/// bottom edge; the swipe after reaching an edge moves on to the neighboring page. A flick never
/// skips a page, and the scroll never rests between two pages.
nonisolated enum PrayerPageSnapper {
    /// A page's vertical extent in the scroll content.
    struct Page: Equatable, Sendable {
        let top: CGFloat
        let height: CGFloat

        var bottom: CGFloat { top + height }
    }

    /// Pages laid out one after another from the top, as in a `VStack` with no spacing.
    static func pages(heights: [CGFloat]) -> [Page] {
        var top: CGFloat = 0
        return heights.map { height in
            defer { top += height }
            return Page(top: top, height: height)
        }
    }

    /// How far a drag must go to move to the neighboring page, as a share of the screen.
    /// Shorter drags settle back.
    static let turnThreshold: CGFloat = 0.12

    /// The resting offset for a scroll that began at `start` and would naturally end at
    /// `proposed`, with a screen `containerHeight` tall.
    static func target(
        start: CGFloat,
        proposed: CGFloat,
        pages: [Page],
        containerHeight: CGFloat
    ) -> CGFloat {
        guard !pages.isEmpty, containerHeight > 0 else { return proposed }

        // The highest offset at which page `index` still fills the screen: its top for a page
        // that fits, its bottom edge for a taller one.
        func lastStop(_ index: Int) -> CGFloat {
            max(pages[index].top, pages[index].bottom - containerHeight)
        }
        func firstStop(_ index: Int) -> CGFloat { pages[index].top }

        // The page in view when the scroll began. A tiny tolerance keeps a page resting exactly
        // at its top from counting as the one before it.
        let current = pages.lastIndex { $0.top <= start + 1 } ?? 0
        let movement = proposed - start
        let atFirstStop = start <= firstStop(current) + 1
        let atLastStop = start >= lastStop(current) - 1
        let turnsPage = abs(movement) >= containerHeight * turnThreshold

        if movement > 0 {
            // Toward later pages: within a tall page, scroll freely up to its bottom edge.
            if !atLastStop {
                return min(proposed, lastStop(current))
            }
            guard turnsPage, current + 1 < pages.count else { return lastStop(current) }
            return firstStop(current + 1)
        } else if movement < 0 {
            // Toward earlier pages: within a tall page, scroll freely up to its top.
            if !atFirstStop {
                return max(proposed, firstStop(current))
            }
            guard turnsPage, current > 0 else { return firstStop(current) }
            // Arrive at the earlier page's end, where the reader left it.
            return lastStop(current - 1)
        } else {
            return min(max(proposed, firstStop(current)), lastStop(current))
        }
    }
}

/// Applies `PrayerPageSnapper` to a vertical scroll view.
struct PrayerPageSnapping: ScrollTargetBehavior {
    let pages: [PrayerPageSnapper.Page]

    /// Uses the shorter, firmer momentum of paging rather than a free scroll's long glide, so a
    /// page turn settles crisply and a light flick doesn't carry as far.
    func properties(context: PropertiesContext) -> Properties {
        var properties = Properties()
        properties.limitsScrolls = true
        return properties
    }

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        target.rect.origin.y = PrayerPageSnapper.target(
            start: context.originalTarget.rect.minY,
            proposed: target.rect.minY,
            pages: pages,
            containerHeight: context.containerSize.height
        )
    }
}
