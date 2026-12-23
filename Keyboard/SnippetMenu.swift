import SwiftUI

/// State of the snippet list shown by long-pressing the globe key
final class SnippetMenuModel: ObservableObject {
    @Published var isVisible = false
    @Published var snippets: [Snippet] = []
    /// The row the finger is on
    @Published var hovered: Int?
    /// The keyboard's height (taller while the syntax row is shown). The list stays within it
    var keyboardHeight = KeyboardView.totalHeight
    /// Where the list is, beside the globe key
    private(set) var area = SnippetMenuLayout.Area(minX: 0, maxX: 0, bottom: 0, isLeftOfKey: false)

    /// key: the globe key. minX and maxX: the limits of the list (all in whole-keyboard coordinates)
    func show(key: CGRect, minX: CGFloat, maxX: CGFloat) {
        area = SnippetMenuLayout.area(key: key, minX: minX, maxX: maxX, keyboardHeight: keyboardHeight)
        // Reload each time it opens so edits in the app are reflected immediately
        snippets = Array(SnippetStore.load().prefix(SnippetMenuLayout.maxRows))
        hovered = nil
        isVisible = true
    }

    func hide() {
        isVisible = false
        hovered = nil
    }

    func hover(at point: CGPoint) {
        let index = SnippetMenuLayout.index(at: point, area: area, rows: snippets.count)
        if hovered != index {
            hovered = index
        }
    }
}

/// Position of the list. Placed beside the globe key, on the side with more room, with its last row next to the key
enum SnippetMenuLayout {
    static let rowHeight: CGFloat = 38
    static let maxRows = Int((KeyboardView.totalHeight - KeyboardView.padding * 2) / rowHeight)

    struct Area: Equatable {
        var minX: CGFloat
        var maxX: CGFloat
        /// The bottom of the list, unless it has too many rows to fit above it
        var bottom: CGFloat
        var isLeftOfKey: Bool
    }

    static func area(key: CGRect, minX: CGFloat, maxX: CGFloat, keyboardHeight: CGFloat) -> Area {
        let padding = KeyboardView.padding
        let gap = KeyboardView.spacing
        let isLeftOfKey = key.minX - minX > maxX - key.maxX
        return Area(
            minX: isLeftOfKey ? minX + padding : key.maxX + gap,
            maxX: isLeftOfKey ? key.minX - gap : maxX - padding,
            // From the bottom row, the list reaches the bottom of the keyboard
            bottom: min(key.maxY + gap, keyboardHeight - padding),
            isLeftOfKey: isLeftOfKey
        )
    }

    static func frame(area: Area, rows: Int) -> CGRect {
        let height = CGFloat(max(rows, 1)) * rowHeight
        // From a key in an upper row, move a long list down so that it does not stick out of the top
        let bottom = max(area.bottom, KeyboardView.padding + height)
        return CGRect(x: area.minX, y: bottom - height, width: area.maxX - area.minX, height: height)
    }

    /// The row at the finger's position. nil if the finger has not reached the list
    static func index(at point: CGPoint, area: Area, rows: Int) -> Int? {
        guard rows > 0 else { return nil }
        let frame = frame(area: area, rows: rows)
        guard area.isLeftOfKey ? point.x <= frame.maxX : point.x >= frame.minX else { return nil }
        // Even if the finger goes above the list, keep the top row selected
        let row = Int(((point.y - frame.minY) / rowHeight).rounded(.down))
        return min(max(row, 0), rows - 1)
    }
}

/// The app this keyboard is contained in. Used to show that app's name even in a split-out app (the keyboard-only app)
enum ContainingApp {
    /// The name shown on the home screen. Kanaria when outside the extension (such as the test app) or when it could not be read
    static let name: String = {
        let url = Bundle.main.bundleURL
        // An extension lives in <app>.app/PlugIns/<extension>.appex
        guard url.pathExtension == "appex",
              let app = Bundle(url: url.deletingLastPathComponent().deletingLastPathComponent()),
              let name = (app.localizedInfoDictionary?["CFBundleDisplayName"]
                  ?? app.infoDictionary?["CFBundleDisplayName"]) as? String,
              !name.isEmpty
        else { return "Kanaria" }
        return name
    }()
}

/// The snippet list. The row the finger is on turns blue, and lifting enters it
struct SnippetMenu: View {
    @ObservedObject var model: SnippetMenuModel
    @Environment(\.keyboardAccent) private var accent
    @Environment(\.keyMetrics) private var metrics

    var body: some View {
        ZStack(alignment: .topLeading) {
            if model.isVisible {
                let frame = SnippetMenuLayout.frame(area: model.area, rows: model.snippets.count)
                VStack(spacing: 0) {
                    if model.snippets.isEmpty {
                        row(Text("定型文は \(ContainingApp.name) アプリで登録").foregroundStyle(Color.secondary), isHovered: false)
                    } else {
                        ForEach(Array(model.snippets.enumerated()), id: \.element.id) { index, snippet in
                            row(
                                Text(snippet.text.replacingOccurrences(of: "\n", with: "⏎")),
                                isHovered: model.hovered == index
                            )
                        }
                    }
                }
                .background(metrics.panelColor)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .shadow(color: .black.opacity(0.35), radius: 6, x: 0, y: 2)
                .frame(width: frame.width, height: frame.height)
                .position(x: frame.midX, y: frame.midY)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func row(_ text: Text, isHovered: Bool) -> some View {
        text
            .font(.system(size: 16))
            .lineLimit(1)
            .truncationMode(.tail)
            .foregroundStyle(isHovered ? metrics.accentTextColor : metrics.backgroundTextColor)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: SnippetMenuLayout.rowHeight)
            .background(isHovered ? accent : Color.clear)
    }
}

/// The globe key. Tap switches between flick and QWERTY, long press shows the snippet list
struct GlobeKey: View {
    let menu: SnippetMenuModel
    /// The limits of the snippet list (whole-keyboard coordinates)
    let menuMinX: CGFloat
    let menuMaxX: CGFloat
    let onTap: () -> Void
    let onMenuOpen: () -> Void
    let onSelect: (Snippet) -> Void

    @State private var isPressed = false

    /// Long-press wait time. Held by reference so it does not trigger a redraw
    private final class Touch {
        var timer: Timer?

        func stop() {
            timer?.invalidate()
            timer = nil
        }
    }

    @State private var touch = Touch()
    @Environment(\.keyMetrics) private var metrics

    var body: some View {
        GeometryReader { geometry in
            KeyFace(color: isPressed ? metrics.functionPressedColor : metrics.functionColor, isPressed: isPressed) {
                Image(systemName: "globe").font(.system(size: 18))
            }
            .foregroundStyle(metrics.functionTextColor)
            .accessibilityHidden(true)
            // Touches are received with UIKit (KeyTouch.swift). Even if the finger slides over the list, this key keeps the touch
            .overlay {
                KeyTouchSurface(
                    identifier: "globe",
                    label: "次のキーボード",
                    traits: .button,
                    kind: "地球儀キー",
                    began: { _ in
                        isPressed = true
                        touch.stop()
                        touch.timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: false) { _ in
                            menu.show(
                                key: geometry.frame(in: .named(KeyboardView.coordinateSpace)), minX: menuMinX, maxX: menuMaxX
                            )
                            onMenuOpen()
                        }
                    },
                    moved: { point, _ in
                        if menu.isVisible {
                            menu.hover(at: keyboardPoint(point, geometry))
                        }
                    },
                    ended: { _, _ in
                        touch.stop()
                        isPressed = false
                        if menu.isVisible {
                            let selected = menu.hovered.flatMap { menu.snippets.indices.contains($0) ? menu.snippets[$0] : nil }
                            menu.hide()
                            if let selected {
                                onSelect(selected)
                            }
                        } else {
                            onTap()
                        }
                    },
                    cancelled: {
                        touch.stop()
                        isPressed = false
                        menu.hide()
                    },
                    activate: onTap
                )
            }
        }
        .onDisappear {
            touch.stop()
            menu.hide()
        }
    }

    /// Convert a position inside the key to a position in the whole keyboard (the snippet list is laid out in whole-keyboard coordinates)
    private func keyboardPoint(_ point: CGPoint, _ geometry: GeometryProxy) -> CGPoint {
        let frame = geometry.frame(in: .named(KeyboardView.coordinateSpace))
        return CGPoint(x: frame.minX + point.x, y: frame.minY + point.y)
    }
}
