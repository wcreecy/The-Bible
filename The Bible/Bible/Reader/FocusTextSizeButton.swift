import SwiftUI

/// Owns the presentation so adjusting text does not disturb the reader's other controls.
struct FocusTextSizeButton: View {
    @Binding var fontSize: Double
    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented = true
        } label: {
            Image(systemName: "textformat")
                .frame(width: 24, height: 24)
        }
        // Round like Back and Full Chapter beside it, leaving the reference more room.
        .buttonBorderShape(.circle)
        .accessibilityLabel("Verse by Verse Text Size")
        .popover(isPresented: $isPresented) {
            FocusTextSizeOptions(fontSize: $fontSize)
                .presentationCompactAdaptation(.popover)
        }
    }
}

private struct FocusTextSizeOptions: View {
    @Binding var fontSize: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Text Size")
                Spacer()
                Text(Int(fontSize), format: .number)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("\(Int(fontSize)) points")
            }
            .font(.headline)

            Slider(value: $fontSize, in: 14...40, step: 1) {
                Text("Verse text size")
            } minimumValueLabel: {
                Image(systemName: "textformat.size.smaller")
                    .accessibilityHidden(true)
            } maximumValueLabel: {
                Image(systemName: "textformat.size.larger")
                    .accessibilityHidden(true)
            }
            .accessibilityValue("\(Int(fontSize)) points")

            Button("Default Text Size") {
                fontSize = 17
            }
            .buttonStyle(.bordered)
            .disabled(fontSize == 17)

            Text("Only applies to Verse by Verse.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(idealWidth: 280, maxWidth: 320)
    }
}

#Preview {
    @Previewable @State var fontSize = 17.0
    FocusTextSizeOptions(fontSize: $fontSize)
}
