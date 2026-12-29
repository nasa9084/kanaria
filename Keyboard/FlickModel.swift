import SwiftUI

/// State of the flick key while being pressed
struct FlickPreview: Equatable {
    /// The key's position (in whole-keyboard coordinates)
    var frame: CGRect
    /// 0: center, 1: left, 2: up, 3: right, 4: down
    var direction: Int
    /// The character entered when the finger lifts
    var text: String
}

/// Conveys the state of the keys being pressed to the overlay display (FlickBubble).
/// With two thumbs, the next key is often pressed before the previous one is released, so each pressed key has its own display.
/// Kept separate from KeyboardState so the whole keyboard does not have to be redrawn
final class FlickModel: ObservableObject {
    struct Entry: Identifiable, Equatable {
        /// The key it belongs to
        let id: ObjectIdentifier
        var preview: FlickPreview
    }

    /// In the order the keys were pressed
    @Published private(set) var entries: [Entry] = []

    /// The display of the key pressed last
    var preview: FlickPreview? { entries.last?.preview }

    /// owner: an object the key keeps while it is on screen
    func update(_ next: FlickPreview?, for owner: AnyObject) {
        let id = ObjectIdentifier(owner)
        let index = entries.firstIndex { $0.id == id }
        switch (index, next) {
        case (let index?, let next?):
            if entries[index].preview != next {
                entries[index].preview = next
            }
        case (let index?, nil):
            entries.remove(at: index)
        case (nil, let next?):
            entries.append(Entry(id: id, preview: next))
        case (nil, nil):
            break
        }
    }

    /// Release everything held (when the keyboard terminates)
    func reset() {
        entries = []
    }
}
