import AppIntents
import SwiftUI
import WidgetKit

struct GuidedPrayerWidget: Widget {
    let kind = "GuidedPrayerWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: GuidedPrayerWidgetAppearanceIntent.self,
            provider: GuidedPrayerProvider()
        ) { entry in
            GuidedPrayerWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Guided Prayer")
        .description("Your prayer week at a glance, with quick ways to pray through your list one topic at a time.")
        .supportedFamilies([
            .systemSmall, .systemMedium, .systemLarge, .systemExtraLarge,
            .accessoryCircular, .accessoryRectangular, .accessoryInline
        ])
    }
}

/// A Control Center and Lock Screen button that opens a guided prayer session.
struct StartPrayerControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "StartPrayerControl") {
            ControlWidgetButton(action: OpenGuidedPrayerIntent(target: .session)) {
                Label("Pray", systemImage: "hands.sparkles.fill")
            }
        }
        .displayName("Start Prayer")
        .description("Begin a guided prayer through your list, from Control Center, the Lock Screen, or the Action button.")
    }
}

#if DEBUG
#Preview("Guided Prayer – medium", as: .systemMedium) {
    GuidedPrayerWidget()
} timeline: {
    GuidedPrayerEntry(date: .now, snapshot: .sample, backgroundStyleRaw: "prayerScene")
    GuidedPrayerEntry(date: .now, snapshot: .sampleWithTitles, backgroundStyleRaw: "prayerScene")
    GuidedPrayerEntry(date: .now, snapshot: .samplePrayed, backgroundStyleRaw: "prayerScene")
}

#Preview("Guided Prayer – small", as: .systemSmall) {
    GuidedPrayerWidget()
} timeline: {
    GuidedPrayerEntry(date: .now, snapshot: .sample, backgroundStyleRaw: "prayerScene")
    GuidedPrayerEntry(date: .now, snapshot: .samplePrayed, backgroundStyleRaw: "prayerScene")
}

#Preview("Guided Prayer – large", as: .systemLarge) {
    GuidedPrayerWidget()
} timeline: {
    GuidedPrayerEntry(date: .now, snapshot: .sample, backgroundStyleRaw: "prayerScene")
    GuidedPrayerEntry(date: .now, snapshot: .sampleWithTitles, backgroundStyleRaw: "prayerScene")
    GuidedPrayerEntry(date: .now, snapshot: .samplePrayed, backgroundStyleRaw: "prayerScene")
    GuidedPrayerEntry(date: .now, snapshot: .sample, backgroundStyleRaw: "midnight")
}

#Preview("Guided Prayer – extra large", as: .systemExtraLarge) {
    GuidedPrayerWidget()
} timeline: {
    GuidedPrayerEntry(date: .now, snapshot: .sample, backgroundStyleRaw: "prayerScene")
}

#Preview("Guided Prayer – Lock Screen rectangular", as: .accessoryRectangular) {
    GuidedPrayerWidget()
} timeline: {
    GuidedPrayerEntry(date: .now, snapshot: .sample, backgroundStyleRaw: "prayerScene")
    GuidedPrayerEntry(date: .now, snapshot: .samplePrayed, backgroundStyleRaw: "prayerScene")
}

#Preview("Guided Prayer – Lock Screen circular", as: .accessoryCircular) {
    GuidedPrayerWidget()
} timeline: {
    GuidedPrayerEntry(date: .now, snapshot: .sample, backgroundStyleRaw: "prayerScene")
    GuidedPrayerEntry(date: .now, snapshot: .samplePrayed, backgroundStyleRaw: "prayerScene")
}
#endif
