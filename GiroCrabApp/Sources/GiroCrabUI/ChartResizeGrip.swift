import SwiftUI

/// A small handle under a chart: dragging it makes the chart taller or shorter (docs/AUSWERTUNG_UI.md).
/// While dragging only `live` changes (no write per frame); the height is stored when the drag ends,
/// so it stays the same on the next launch. A double click goes back to the standard height.
/// The drag is measured in global coordinates: the grip moves with the growing chart, and local
/// coordinates fed that movement back into the drag (the chart flickered).
struct ChartResizeGrip: View {
    @Binding var stored: Double
    @Binding var live: Double?
    let range: ClosedRange<Double>
    let standard: Double
    @State private var start: Double?

    private var current: Double { live ?? stored }

    var body: some View {
        Capsule()
            .fill(Theme.tertiary.opacity(0.45))
            .frame(width: 36, height: 4)
            .frame(maxWidth: .infinity, minHeight: 12)
            .contentShape(Rectangle())
            #if os(macOS)
            .onHover { inside in if inside { NSCursor.resizeUpDown.push() } else { NSCursor.pop() } }
            #endif
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    let base = start ?? stored
                    start = base
                    live = min(range.upperBound, max(range.lowerBound, (base + value.translation.height).rounded()))
                }
                .onEnded { _ in
                    if let live { stored = live }
                    live = nil
                    start = nil
                })
            .onTapGesture(count: 2) { stored = standard }
            .help("Ziehen ändert die Höhe, Doppelklick stellt sie zurück")
            .accessibilityElement()
            .accessibilityLabel(Text("Diagrammhöhe"))
            .accessibilityValue(Text(verbatim: "\(Int(current))"))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: stored = min(range.upperBound, stored + 40)
                case .decrement: stored = max(range.lowerBound, stored - 40)
                @unknown default: break
                }
            }
    }
}

extension View {
    /// Text in a chart grows a little with the chart (at most 1.2×): readable, but the chart keeps the room.
    func chartTextScale(height: Double, standard: Double, base: CGFloat) -> some View {
        environment(\.textScale, base * CGFloat(min(1.2, max(1, 1 + (height / standard - 1) * 0.08))))
            .environment(\.pieTextScale, PieScale.text(height: height, standard: standard))
    }
}

extension EnvironmentValues {
    /// Growth of a pie's legend with the pie (`PieScale`), on top of the chart's own text scale.
    @Entry var pieTextScale: CGFloat = 1
}

/// A pie's legend grows with the pie, clearly but slower than the pie itself: double the height, 1.27× the text.
enum PieScale {
    static func text(height: Double, standard: Double) -> CGFloat {
        CGFloat(min(1.8, max(1, pow(height / standard, 0.35))))
    }

    /// Rows of one legend column that fit; a legend that fits whole is one list.
    static func rows(height: CGFloat, rowHeight: CGFloat, count: Int) -> Int {
        max(1, min(count, Int(height / rowHeight)))
    }
}
