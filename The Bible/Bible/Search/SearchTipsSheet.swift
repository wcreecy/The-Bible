import SwiftUI

/// "What Can I Search For?" from the empty search screen: the same explanation as Explore's
/// Search page. Tapping an example runs it in the search already open.
struct SearchTipsSheet: View {
    let onSearch: (String) -> Void

    @Environment(\.dismiss) private var dismiss

    private var tint: Color {
        ExploreSection.item(for: .feature(.search))?.accent ?? .accentColor
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                ExploreDetailSectionsView(
                    sections: [ExploreSection.searchKinds, ExploreSection.narrowingSearch],
                    tint: tint
                ) { search in
                    onSearch(search)
                    dismiss()
                }
                .padding()
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .navigationTitle("What Can I Search For?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
