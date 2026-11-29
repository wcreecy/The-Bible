import SwiftUI

/// A topic's notes as prayer points: one per line, in groups wherever the person left a
/// blank line.
nonisolated enum PrayerNotePoints {
    static func groups(from notes: String) -> [[String]] {
        var groups: [[String]] = []
        var current: [String] = []
        for line in notes.components(separatedBy: .newlines) {
            let point = line.trimmingCharacters(in: .whitespaces)
            if point.isEmpty {
                if !current.isEmpty { groups.append(current) }
                current = []
            } else {
                current.append(point)
            }
        }
        if !current.isEmpty { groups.append(current) }
        return groups
    }
}

/// A topic's notes on the prayer screen: the person's own points, the main thing to pray
/// through, on a soft panel that sets them apart from the prompt and verse.
struct PrayerNotePointsView: View {
    let notes: String

    /// Lifts the dot from the baseline to the middle of a line's lowercase letters.
    @ScaledMetric(relativeTo: .title3) private var dotLift: CGFloat = 5
    @ScaledMetric(relativeTo: .title3) private var dotSize: CGFloat = 7

    var body: some View {
        let groups = PrayerNotePoints.groups(from: notes)
        VStack(alignment: .leading, spacing: 32) {
            ForEach(groups.indices, id: \.self) { groupIndex in
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(groups[groupIndex].indices, id: \.self) { pointIndex in
                        point(groups[groupIndex][pointIndex])
                    }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Dark enough to keep white text clear over the lighter dawn and day skies.
        .background(.black.opacity(0.24), in: .rect(cornerRadius: 22))
        .overlay {
            RoundedRectangle(cornerRadius: 22)
                .strokeBorder(.white.opacity(0.14), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Prayer points")
        .accessibilityValue(groups.joined().joined(separator: ", "))
    }

    private func point(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Circle()
                .fill(.white.opacity(0.75))
                .frame(width: dotSize, height: dotSize)
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] + dotLift }
            Text(text)
                .font(.title3.weight(.medium))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

#Preview("Zoe's Protection") {
    ZStack {
        PrayerSceneBackground(scene: .dunes, time: .night)
            .ignoresSafeArea()
        PrayerNotePointsView(notes: """
            Spiritual wellness
            Safety at school while eating, playing and learning
            Any physical dangers
            Line 4
            Line 5
            Line 6
            Line 7 (I'm going to put a space after this)

            Line 8
            Line 9
            Line 10
            """)
            .padding(28)
    }
    .environment(\.colorScheme, .dark)
}
