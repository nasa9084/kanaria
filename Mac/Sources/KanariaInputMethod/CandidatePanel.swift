import Cocoa
import Composition
import SwiftUI

/// The window with the candidates, next to the text being typed. Never takes the keyboard from the application
final class CandidatePanel {
    private let panel: NSPanel
    private let host: NSHostingView<CandidateList>
    /// The controller it shows candidates for. Another one hiding its own must not close it: when the user goes from one
    /// text field to another, the new one can begin before the old one ends
    private weak var owner: AnyObject?

    init() {
        host = NSHostingView(rootView: CandidateList(candidates: .init(texts: [], selected: nil, position: 0), choose: { _ in }))
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.contentView = host
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
    }

    func show(
        _ candidates: Composer.Candidates, below line: NSRect, level: Int, for owner: AnyObject, choose: @escaping (Int) -> Void
    ) {
        self.owner = owner
        host.rootView = CandidateList(candidates: candidates, choose: choose)
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
        // Above the application's window, also when that is a menu or Spotlight
        panel.level = NSWindow.Level(max(level, NSWindow.Level.popUpMenu.rawValue) + 1)
        panel.setFrame(NSRect(origin: origin(for: size, below: line), size: size), display: true)
        panel.invalidateShadow()
        panel.orderFrontRegardless()
    }

    func hide(for owner: AnyObject) {
        guard self.owner == nil || self.owner === owner else { return }
        self.owner = nil
        panel.orderOut(nil)
    }

    private func origin(for size: NSSize, below line: NSRect) -> NSPoint {
        let gap: CGFloat = 4
        let screen = NSScreen.screens.first { $0.frame.contains(line.origin) } ?? NSScreen.main
        guard let area = screen?.visibleFrame else { return line.origin }
        var origin = NSPoint(x: line.minX - CandidateList.textInset, y: line.minY - gap - size.height)
        // No room below: above the line, so that the text stays visible
        if origin.y < area.minY { origin.y = line.maxY + gap }
        origin.y = min(origin.y, area.maxY - size.height)
        origin.x = max(area.minX, min(origin.x, area.maxX - size.width))
        return origin
    }
}

struct CandidateList: View {
    let candidates: Composer.Candidates
    let choose: (Int) -> Void

    /// From the edge of the window to the text of a candidate, so that it lines up with the text being typed
    static let textInset: CGFloat = 30

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(candidates.page), id: \.self) { index in
                row(index)
            }
            footer
        }
        .padding(5)
        .frame(minWidth: 120, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 9))
        .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(.separator) }
        .fixedSize()
    }

    private func row(_ index: Int) -> some View {
        let isSelected = index == candidates.selected
        return HStack(spacing: 0) {
            Text(candidates.selected == nil ? "" : String(index - candidates.page.lowerBound + 1))
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.8)) : AnyShapeStyle(.secondary))
                .frame(width: Self.textInset - 10, alignment: .leading)
            Text(candidates.texts[index])
                .font(.system(size: 15))
                .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: 480, alignment: .leading)
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isSelected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 5))
        .contentShape(Rectangle())
        .onTapGesture { choose(index) }
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder private var footer: some View {
        if let selected = candidates.selected {
            if candidates.texts.count > Composer.Candidates.pageSize {
                note("\(selected + 1)/\(candidates.texts.count)").frame(maxWidth: .infinity, alignment: .trailing)
            }
        } else {
            note("Tabキーで選ぶ")
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 10).monospacedDigit()).foregroundStyle(.secondary).padding(.horizontal, 5).padding(.top, 3)
    }
}
