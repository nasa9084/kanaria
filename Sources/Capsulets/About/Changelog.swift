import Foundation

/// What changed in each version, read from CHANGELOG.md in the app.
/// The same file is where the App Store's "What's New" text comes from, so the changes are written only once.
/// Only the few Markdown forms the file uses are read: "## <version>", "### <group title>" and "- <change>" on one line
struct Changelog {
    struct Release: Identifiable, Equatable {
        let version: String
        var groups: [Group] = []

        var id: String { version }
    }

    struct Group: Equatable {
        /// nil for the changes right under the version
        let title: String?
        var changes: [String] = []
    }

    /// Newest first, as in the file
    let releases: [Release]

    init(markdown: String) {
        var releases: [Release] = []
        for line in markdown.split(whereSeparator: \.isNewline) {
            if line.hasPrefix("## ") {
                releases.append(Release(version: Self.text(line, after: "## ")))
            } else if releases.isEmpty {
                continue
            } else if line.hasPrefix("### ") {
                releases[releases.count - 1].groups.append(Group(title: Self.text(line, after: "### ")))
            } else if line.hasPrefix("- ") {
                let release = releases.count - 1
                if releases[release].groups.isEmpty { releases[release].groups.append(Group(title: nil)) }
                releases[release].groups[releases[release].groups.count - 1].changes.append(Self.text(line, after: "- "))
            }
        }
        self.releases = releases
    }

    /// The one in the app. Empty if the file is missing (the unit tests check that it is there)
    static let bundled: Changelog = {
        guard let url = Bundle.main.url(forResource: "CHANGELOG", withExtension: "md"),
              let markdown = try? String(contentsOf: url, encoding: .utf8) else { return Changelog(markdown: "") }
        return Changelog(markdown: markdown)
    }()

    private static func text(_ line: Substring, after prefix: String) -> String {
        line.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
    }
}
