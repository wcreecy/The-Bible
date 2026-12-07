import SwiftUI

/// The quiet page before the closing: time to stop asking and listen. One line of Scripture
/// shows as the page arrives, then fades, leaving only the scene; a tap brings it back.
/// Turned on and off in Settings › Prayer Timer (Time to Listen).
struct PrayerListenPage: View {
    /// Whether the page is the one on screen. The pages are all laid out at once, so the fade
    /// starts on arrival rather than when the view appears.
    let isCurrent: Bool

    @State private var showsLine = true
    /// Bumped by a tap, to show the line again and restart its fade.
    @State private var reveals = 0

    /// How long the line stays before it fades.
    static let lineDuration: Duration = .seconds(6)

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            Text("Be Still")
                .font(.subheadline.weight(.bold))
                .textCase(.uppercase)
                .tracking(2)
                .foregroundStyle(.white.opacity(0.7))

            VStack(alignment: .leading, spacing: 12) {
                Text("“Be still, and know that I am God.”")
                    .font(.title2.italic())
                    .fixedSize(horizontal: false, vertical: true)
                Text("Psalms 46:10")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.6))
            }
            .opacity(showsLine ? 1 : 0)
        }
        // The whole quiet area answers a tap, not just the words.
        .frame(maxWidth: .infinity, minHeight: 320, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture {
            reveals += 1
        }
        .task(id: TaskID(isCurrent: isCurrent, reveals: reveals)) {
            guard isCurrent else {
                // Ready for the next arrival.
                showsLine = true
                return
            }
            withAnimation(.easeInOut(duration: 0.6)) { showsLine = true }
            try? await Task.sleep(for: Self.lineDuration)
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 2.5)) { showsLine = false }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Be still. Time to listen.")
        .accessibilityHint("Use Next when you're ready.")
        .accessibilityIdentifier("prayerSessionListenPage")
    }

    private struct TaskID: Equatable {
        let isCurrent: Bool
        let reveals: Int
    }
}
