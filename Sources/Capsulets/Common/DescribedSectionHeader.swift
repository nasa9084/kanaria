import SwiftUI

/// The header of a settings section with its explanation right under the title, before the settings themselves
struct DescribedSectionHeader: View {
    let title: String
    let description: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.lineSeed(.subheadline, bold: true))
            Text(description)
                .font(.lineSeed(.footnote))
        }
    }
}
