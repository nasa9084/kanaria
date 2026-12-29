import SwiftUI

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

/// The snippet list. The row the finger is on turns blue, and lifting enters it. A category opens its snippets beside it
struct SnippetMenu: View {
    @ObservedObject var model: SnippetMenuModel
    @Environment(\.keyboardAccent) private var accent
    @Environment(\.keyMetrics) private var metrics
    @Environment(\.candidateFont) private var candidateFont

    var body: some View {
        ZStack(alignment: .topLeading) {
            if model.isVisible {
                list(in: SnippetMenuLayout.frame(area: model.area, rows: model.items.count)) {
                    if model.items.isEmpty {
                        row(Text("定型文は \(ContainingApp.name) アプリで登録").foregroundStyle(Color.secondary), isHovered: false)
                    } else {
                        ForEach(Array(model.items.enumerated()), id: \.element.id) { index, item in
                            switch item {
                            case .snippet(let snippet):
                                row(text(snippet), isHovered: model.hover.row == index)
                            case .category(let name, _):
                                categoryRow(name, isOpen: model.hover.row == index)
                            }
                        }
                    }
                }
                if let open = model.openCategory {
                    list(in: open.frame) {
                        ForEach(Array(open.snippets.enumerated()), id: \.element.id) { index, snippet in
                            row(text(snippet), isHovered: model.hover.contentRow == index)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func list(in frame: CGRect, @ViewBuilder rows: () -> some View) -> some View {
        VStack(spacing: 0, content: rows)
            .background(metrics.panelColor)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .shadow(color: .black.opacity(0.35), radius: 6, x: 0, y: 2)
            .frame(width: frame.width, height: frame.height)
            .position(x: frame.midX, y: frame.midY)
    }

    private func text(_ snippet: Snippet) -> Text {
        Text(snippet.text.replacingOccurrences(of: "\n", with: "⏎"))
    }

    private func row(_ text: Text, isHovered: Bool) -> some View {
        text
            .font(candidateFont, size: 16)
            .lineLimit(1)
            .truncationMode(.tail)
            .foregroundStyle(isHovered ? metrics.accentTextColor : metrics.backgroundTextColor)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: SnippetMenuLayout.rowHeight)
            .background(isHovered ? accent : Color.clear)
    }

    /// The name and the arrow stay on the key's side, where the open category does not cover them.
    /// The color is lighter than a snippet's: lifting the finger here enters nothing
    private func categoryRow(_ name: String, isOpen: Bool) -> some View {
        let isLeftOfKey = model.area.isLeftOfKey
        return HStack(spacing: 6) {
            if isLeftOfKey {
                Image(systemName: "chevron.left").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.secondary)
            }
            Text(name)
                .font(candidateFont, size: 16, weight: .medium)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !isLeftOfKey {
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.secondary)
            }
        }
        .foregroundStyle(metrics.backgroundTextColor)
        .padding(.horizontal, 12)
        .frame(width: SnippetMenuLayout.categoryWidth(area: model.area))
        .frame(maxWidth: .infinity, alignment: isLeftOfKey ? .trailing : .leading)
        .frame(height: SnippetMenuLayout.rowHeight)
        .background(isOpen ? accent.opacity(0.25) : Color.clear)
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
                            let selected = menu.selection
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
