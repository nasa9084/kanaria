import SwiftUI

/// The header of a settings section with its explanation right under the title, before the settings themselves.
/// Sections without a title keep their explanation in the footer.
/// Explain only what the title, the controls and the pictures do not already say
struct DescribedSectionHeader<Title: View, Description: View>: View {
    @ViewBuilder let title: Title
    @ViewBuilder let description: Description

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            title
                .font(.lineSeed(.body, bold: true))
            // The same size as the explanations in the footers of the sections without a title
            description
                .font(.lineSeed(.body))
        }
        // iOS before 26 would show "iPhone" in a header in capitals
        .textCase(nil)
    }
}

extension DescribedSectionHeader where Title == Text, Description == EmptyView {
    /// A title that needs no explanation, in the same style
    init(title: String) {
        self.init { Text(title) } description: { EmptyView() }
    }
}

extension DescribedSectionHeader where Title == Text, Description == Text {
    init(title: String, description: String) {
        self.init { Text(title) } description: { Text(description) }
    }
}
