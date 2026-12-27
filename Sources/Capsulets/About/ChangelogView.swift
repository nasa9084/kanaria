import SwiftUI

/// What changed in each version, newest first. Opened from "about this app" and from the introduction of the new features
struct ChangelogView: View {
    var changelog = Changelog.bundled

    var body: some View {
        List {
            ForEach(changelog.releases) { release in
                Section {
                    ForEach(Array(release.groups.enumerated()), id: \.offset) { _, group in
                        if let title = group.title {
                            Text(title)
                                .font(.lineSeed(.subheadline, bold: true))
                                .foregroundStyle(.secondary)
                                .accessibilityAddTraits(.isHeader)
                        }
                        ForEach(Array(group.changes.enumerated()), id: \.offset) { _, change in
                            Text(change)
                        }
                    }
                } header: {
                    Text("バージョン \(release.version)")
                        .font(.lineSeed(.body, bold: true))
                        // iOS before 26 would show headers in capitals
                        .textCase(nil)
                        .accessibilityIdentifier("changelog-\(release.version)")
                }
            }
        }
        .navigationTitle("更新履歴")
        .navigationBarTitleDisplayMode(.inline)
    }
}
