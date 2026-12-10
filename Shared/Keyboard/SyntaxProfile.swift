import Foundation

// Syntax keys: a row of keys above the ordinary keys that enters markup such as Markdown.
//
// What the row holds is a syntax profile. A profile can build on another one (its base): it takes the base's keys,
// replaces the keys whose ID it reuses, and appends its own new keys after them. So "Markdown + Hugo" is the Markdown
// profile with a different heading key and a shortcode key, and a later profile (another static site generator, or one the
// user builds) can build on either without copying them. The types are Codable so that profiles can later come from a file.

/// What a syntax key does when it is entered
enum SyntaxAction: Codable, Equatable {
    /// Insert a template. `{sel}` stands for the selected text (empty when nothing is selected) and `{|}` for where the
    /// cursor ends up. With nothing selected the cursor goes to `{sel}`, so "**{sel}**" leaves it between the asterisks.
    /// Without either marker the cursor stays after the inserted text
    case template(String)
    /// Put a prefix at the start of the current line, or take it off if the line already has it. A line that starts with
    /// another prefix of the same family has that one replaced (a list item becomes a quote, H2 becomes H1, and so on)
    case toggleLinePrefix(String, family: [String])
    /// Go to the next prefix of the list each time: none → the first → the second → … → the last → none.
    /// A line with another prefix of the family (one not in the list) goes to the first
    case cycleLinePrefix([String], family: [String])
}

/// One direction of a syntax key
struct SyntaxFlick: Codable, Equatable {
    /// What is shown while the finger is on it (and on the key for the center). Unique within a key
    var label: String
    var action: SyntaxAction
}

/// A key of the syntax row. It is a flick key: the center is entered by a tap, the other four by flicking
struct SyntaxKey: Codable, Equatable, Identifiable {
    /// Lets a profile replace a key of its base
    var id: String
    /// Shown on the key (the center's label if omitted)
    var title: String?
    var center: SyntaxFlick
    var left: SyntaxFlick?
    var up: SyntaxFlick?
    var right: SyntaxFlick?
    var down: SyntaxFlick?

    /// In the order of flick keys: [center, left, up, right, down] (nil: nothing in that direction)
    var flicks: [SyntaxFlick?] { [center, left, up, right, down] }

    /// Labels for the flick key. An empty label means nothing in that direction
    var labels: [String] { flicks.map { $0?.label ?? "" } }

    /// The action for the label the flick key entered
    func action(for label: String) -> SyntaxAction? {
        flicks.compactMap { $0 }.first { $0.label == label }?.action
    }
}

/// A set of syntax keys, possibly built on another profile
struct SyntaxProfile: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    /// The text field's textContentType values that ask for this profile (see `SyntaxProfiles.profile(forContentType:)`)
    var contentTypes: [String]
    /// The profile this one builds on
    var base: String?
    /// Keys whose ID is in the base replace that key in place; the others are added at the end
    var keys: [SyntaxKey]
}

enum SyntaxProfiles {
    static let all: [SyntaxProfile] = [markdown, hugo]

    static func profile(id: String) -> SyntaxProfile? {
        all.first { $0.id == id }
    }

    /// The profile a text field asks for. An app that wants the syntax keys sets its field's textContentType to one of a
    /// profile's contentTypes (for example `UITextContentType(rawValue: "markdown")`); other fields get no syntax keys.
    /// Compared without regard to case
    static func profile(forContentType contentType: String?) -> SyntaxProfile? {
        guard let contentType = contentType?.lowercased(), !contentType.isEmpty else { return nil }
        return all.first { $0.contentTypes.contains(contentType) }
    }

    /// The keys of a profile with its bases applied. Empty for an unknown ID
    static func keys(for id: String) -> [SyntaxKey] {
        keys(for: id, visited: [])
    }

    private static func keys(for id: String, visited: Set<String>) -> [SyntaxKey] {
        // A loop of bases would never end: stop at the first profile seen twice
        guard let profile = profile(id: id), !visited.contains(id) else { return [] }
        var keys = profile.base.map { Self.keys(for: $0, visited: visited.union([id])) } ?? []
        for key in profile.keys {
            if let index = keys.firstIndex(where: { $0.id == key.id }) {
                keys[index] = key
            } else {
                keys.append(key)
            }
        }
        return keys
    }

    // MARK: - Markdown

    static let headings = ["# ", "## ", "### ", "#### ", "##### ", "###### "]
    /// Prefixes of block lines that replace each other
    static let blocks = ["- ", "* ", "1. ", "- [ ] ", "- [x] ", "> "]

    static let markdown = SyntaxProfile(
        id: "markdown",
        title: "Markdown",
        // "net.daringfireball.markdown" is Markdown's uniform type identifier
        contentTypes: ["markdown", "net.daringfireball.markdown"],
        base: nil,
        keys: [
            SyntaxKey(
                id: "heading",
                center: SyntaxFlick(label: "#", action: .cycleLinePrefix(["# ", "## ", "### ", "#### "], family: headings)),
                left: SyntaxFlick(label: "H2", action: .toggleLinePrefix("## ", family: headings)),
                up: SyntaxFlick(label: "H1", action: .toggleLinePrefix("# ", family: headings)),
                right: SyntaxFlick(label: "H3", action: .toggleLinePrefix("### ", family: headings))
            ),
            SyntaxKey(
                id: "list",
                center: SyntaxFlick(label: "-", action: .toggleLinePrefix("- ", family: blocks)),
                left: SyntaxFlick(label: "1.", action: .toggleLinePrefix("1. ", family: blocks)),
                up: SyntaxFlick(label: "☐", action: .toggleLinePrefix("- [ ] ", family: blocks)),
                right: SyntaxFlick(label: ">", action: .toggleLinePrefix("> ", family: blocks))
            ),
            SyntaxKey(
                id: "emphasis",
                center: SyntaxFlick(label: "**", action: .template("**{sel}**")),
                left: SyntaxFlick(label: "*", action: .template("*{sel}*")),
                up: SyntaxFlick(label: "~~", action: .template("~~{sel}~~"))
            ),
            SyntaxKey(
                id: "code",
                center: SyntaxFlick(label: "`", action: .template("`{sel}`")),
                up: SyntaxFlick(label: "```", action: .template("```\n{sel}\n```"))
            ),
            SyntaxKey(
                id: "link",
                title: "[]()",
                center: SyntaxFlick(label: "[]()", action: .template("[{sel}]({|})")),
                left: SyntaxFlick(label: "<>", action: .template("<{sel}>")),
                up: SyntaxFlick(label: "![]()", action: .template("![{sel}]({|})")),
                right: SyntaxFlick(label: "[^]", action: .template("[^{sel}]"))
            ),
            SyntaxKey(
                id: "symbols",
                title: "|\\",
                center: SyntaxFlick(label: "|", action: .template("|")),
                left: SyntaxFlick(label: "\\", action: .template("\\")),
                up: SyntaxFlick(label: "---", action: .template("---\n"))
            ),
        ]
    )

    // MARK: - Markdown + Hugo

    static let hugo = SyntaxProfile(
        id: "hugo",
        title: "Markdown + Hugo",
        contentTypes: ["markdown+hugo"],
        base: "markdown",
        keys: [
            // The page title is in the front matter, so headings in the body start at H2
            SyntaxKey(
                id: "heading",
                center: SyntaxFlick(label: "#", action: .cycleLinePrefix(["## ", "### ", "#### "], family: headings)),
                left: SyntaxFlick(label: "H2", action: .toggleLinePrefix("## ", family: headings)),
                up: SyntaxFlick(label: "H1", action: .toggleLinePrefix("# ", family: headings)),
                right: SyntaxFlick(label: "H3", action: .toggleLinePrefix("### ", family: headings))
            ),
            SyntaxKey(
                id: "hugo-shortcode",
                title: "{{<",
                center: SyntaxFlick(label: "{{<", action: .template("{{< {sel} >}}")),
                left: SyntaxFlick(label: "{{%", action: .template("{{% {sel} %}}")),
                up: SyntaxFlick(label: "ref", action: .template("{{< ref \"{sel}\" >}}")),
                right: SyntaxFlick(label: "{{</", action: .template("{{< /{sel} >}}")),
                down: SyntaxFlick(label: "more", action: .template("<!--more-->"))
            ),
        ]
    )
}

/// How a syntax action changes the text, worked out from the text around the cursor (no text field involved, so it can be tested)
enum SyntaxEditor {
    /// Text to insert, then how far to move the cursor (UTF-16 units, negative is back)
    struct Insertion: Equatable {
        var text: String
        var cursorOffset: Int
    }

    static func expand(_ template: String, selection: String?) -> Insertion {
        let selection = selection ?? ""
        let cursorMarker = "{|}"
        let selectionMarker = "{sel}"
        // Where the cursor goes: the cursor marker, or with nothing selected the selection marker, or the end
        let marker: String? = selection.isEmpty && template.contains(selectionMarker)
            ? selectionMarker
            : (template.contains(cursorMarker) ? cursorMarker : nil)
        var cursorFromEnd = 0
        if let marker, let range = template.range(of: marker) {
            let after = String(template[range.upperBound...])
                .replacingOccurrences(of: cursorMarker, with: "")
                .replacingOccurrences(of: selectionMarker, with: selection)
            cursorFromEnd = after.utf16.count
        }
        let text = template
            .replacingOccurrences(of: cursorMarker, with: "")
            .replacingOccurrences(of: selectionMarker, with: selection)
        return Insertion(text: text, cursorOffset: -cursorFromEnd)
    }

    /// A change at the start of a line: move the cursor, delete backward, insert, move the cursor again
    struct LineEdit: Equatable {
        /// UTF-16 units to move before deleting (to just after the old prefix)
        var moveBefore: Int
        /// Characters to delete backward (the old prefix)
        var deleteCount: Int
        var insert: String
        /// UTF-16 units to move after inserting (back to where the cursor was in the line)
        var moveAfter: Int
    }

    /// The line edit for a line-prefix action. `before` and `after` are the line's text before and after the cursor.
    /// nil when the action is not a line-prefix action or there is nothing to change
    static func lineEdit(_ action: SyntaxAction, before: String, after: String) -> LineEdit? {
        let line = before + after
        let newPrefix: String
        let family: [String]
        switch action {
        case .template:
            return nil
        case .toggleLinePrefix(let prefix, let prefixes):
            family = prefixes.contains(prefix) ? prefixes : prefixes + [prefix]
            newPrefix = currentPrefix(of: line, in: family) == prefix ? "" : prefix
        case .cycleLinePrefix(let prefixes, let prefixFamily):
            family = prefixFamily + prefixes.filter { !prefixFamily.contains($0) }
            if let current = currentPrefix(of: line, in: family), let index = prefixes.firstIndex(of: current) {
                newPrefix = index + 1 < prefixes.count ? prefixes[index + 1] : ""
            } else {
                newPrefix = prefixes.first ?? ""
            }
        }
        let old = currentPrefix(of: line, in: family) ?? ""
        guard old != newPrefix else { return nil }
        let cursor = before.utf16.count
        let oldLength = old.utf16.count
        // A cursor inside the old prefix ends up just after the new one
        let moveAfter = cursor >= oldLength ? cursor - oldLength : 0
        return LineEdit(
            moveBefore: oldLength - cursor,
            deleteCount: old.count,
            insert: newPrefix,
            moveAfter: moveAfter
        )
    }

    /// The longest prefix of the family the line starts with ("- [ ] " rather than "- ")
    static func currentPrefix(of line: String, in family: [String]) -> String? {
        family.filter { line.hasPrefix($0) }.max { $0.count < $1.count }
    }
}
