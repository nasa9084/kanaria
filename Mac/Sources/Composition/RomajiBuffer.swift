/// The text being typed: kana made from letters, with a cursor.
struct RomajiBuffer: Equatable {
    /// What one or more keys made
    private struct Element: Equatable {
        var kana: String
        /// The keys, to get the letters back (F10)
        var typed: String
    }

    private var elements: [Element] = []
    /// How many elements are before the cursor
    private var cursorIndex = 0
    /// Letters at the cursor that do not make a kana yet
    private(set) var pending = ""
    /// Letters stay letters, since a capital one was typed
    private(set) var isLatin = false

    var isEmpty: Bool { elements.isEmpty && pending.isEmpty }
    var isCursorAtEnd: Bool { cursorIndex == elements.count }

    /// The kana before the cursor, without `pending`
    var beforeCursor: String { elements[..<cursorIndex].map(\.kana).joined() }
    var afterCursor: String { elements[cursorIndex...].map(\.kana).joined() }
    /// What is shown while typing
    var text: String { beforeCursor + pending + afterCursor }

    // MARK: - Typing

    mutating func insert(_ character: Character, settings: CompositionSettings) {
        if character.isASCII, character.isUppercase, !isLatin {
            finishPending()
            isLatin = true
        }
        if isLatin {
            insertElement(Element(kana: String(character), typed: String(character)))
            return
        }
        if character.isASCII, character.isLetter || RomajiTable.kana(for: pending + String(character)) != nil {
            pending.append(character)
            resolvePending()
            return
        }
        finishPending()
        if character.isASCII, character.isNumber { keepPunctuationInNumber() }
        insertElement(Element(kana: settings.symbol(for: character), typed: String(character)))
    }

    /// Go on in kana after letters
    mutating func endLatin() { isLatin = false }

    private mutating func insertElement(_ element: Element) {
        elements.insert(element, at: cursorIndex)
        cursorIndex += 1
    }

    /// Turn as much of `pending` into kana as is certain
    private mutating func resolvePending() {
        while !pending.isEmpty {
            if let kana = RomajiTable.kana(for: pending) {
                insertElement(Element(kana: kana, typed: pending))
                pending = ""
                return
            }
            if RomajiTable.isPrefix(pending) { return }
            let first = pending.removeFirst()
            if first == "n" {
                insertElement(Element(kana: "ん", typed: "n"))
            } else if first == pending.first || (first == "t" && pending.first == "c"), first.isLetter {
                // kitte, and matcha
                insertElement(Element(kana: "っ", typed: String(first)))
            } else {
                insertElement(Element(kana: String(first), typed: String(first)))
            }
        }
    }

    /// No more letters will follow
    mutating func finishPending() {
        if pending == "n" {
            insertElement(Element(kana: "ん", typed: "n"))
        } else if !pending.isEmpty {
            for letter in pending { insertElement(Element(kana: String(letter), typed: String(letter))) }
        }
        pending = ""
    }

    /// 3。14 is 3.14, and 1ー2 is 1-2. Called before a digit goes in
    private mutating func keepPunctuationInNumber() {
        guard cursorIndex >= 2, elements[cursorIndex - 2].typed.allSatisfy({ $0.isASCII && $0.isNumber }),
            [".", ",", "-"].contains(elements[cursorIndex - 1].typed)
        else { return }
        elements[cursorIndex - 1].kana = elements[cursorIndex - 1].typed
    }

    // MARK: - Deleting and moving

    mutating func deleteBackward() {
        if !pending.isEmpty {
            pending.removeLast()
        } else if cursorIndex > 0 {
            split(at: cursorIndex - 1)
            cursorIndex -= 1
            elements.remove(at: cursorIndex)
        }
        if isEmpty { isLatin = false }
    }

    mutating func deleteForward() {
        finishPending()
        guard cursorIndex < elements.count else { return }
        split(at: cursorIndex)
        elements.remove(at: cursorIndex)
        if isEmpty { isLatin = false }
    }

    mutating func moveLeft() {
        finishPending()
        guard cursorIndex > 0 else { return }
        split(at: cursorIndex - 1)
        cursorIndex -= 1
    }

    mutating func moveRight() {
        finishPending()
        guard cursorIndex < elements.count else { return }
        split(at: cursorIndex)
        cursorIndex += 1
    }

    mutating func moveToStart() {
        finishPending()
        cursorIndex = 0
    }

    mutating func moveToEnd() {
        finishPending()
        cursorIndex = elements.count
    }

    /// Cut an element into one for each kana (しゃ into し and ゃ)
    private mutating func split(at index: Int) {
        let element = elements[index]
        guard element.kana.count > 1 else { return }
        elements.replaceSubrange(index...index, with: element.kana.map { Element(kana: String($0), typed: RomajiTable.letters(for: $0)) })
        if index < cursorIndex { cursorIndex += element.kana.count - 1 }
    }

    // MARK: - The letters

    /// The keys that made a part of the text, counted in characters
    func typed(in range: Range<Int>) -> String {
        var typed = ""
        var start = 0
        for element in elements {
            let end = start + element.kana.count
            defer { start = end }
            let overlap = max(start, range.lowerBound)..<max(max(start, range.lowerBound), min(end, range.upperBound))
            if overlap.isEmpty { continue }
            if overlap.count == element.kana.count {
                typed += element.typed
            } else {
                typed += element.kana.dropFirst(overlap.lowerBound - start).prefix(overlap.count).map(RomajiTable.letters(for:)).joined()
            }
        }
        return typed
    }
}
