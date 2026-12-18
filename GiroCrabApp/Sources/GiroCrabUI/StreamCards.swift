import SwiftUI

/// The cards above the booking list as tiles (docs/KACHELN_UI.md; the forecast is part of the header chart): their order is the user's
/// (grip ⠿ at the top left, drag onto another card), each folds with its own chevron and is sized
/// with the grip below it. The bookings stay below them, the largest part of the page.
enum StreamCard: String, CaseIterable, Identifiable {
    case cashflow, budgets
    static let orderKey = "stream.cardOrder"
    /// Cards the user switched off (right click › Ausblenden, Menü Ansicht).
    static let hiddenKey = "stream.hiddenCards"
    static let dragPrefix = "girocrab-stream-card:"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .cashflow: String(localized: "Cashflow")
        case .budgets: String(localized: "Budgets")
        }
    }

    /// The stored order; cards missing from it keep their standard place at the end.
    static func order(_ raw: String) -> [StreamCard] {
        let stored = raw.split(separator: ",").compactMap { StreamCard(rawValue: String($0)) }
        var seen = Set<StreamCard>()
        let unique = stored.filter { seen.insert($0).inserted }
        return unique + allCases.filter { !seen.contains($0) }
    }

    static func encode(_ order: [StreamCard]) -> String { order.map(\.rawValue).joined(separator: ",") }

    static func hidden(_ raw: String) -> Set<StreamCard> { Set(raw.split(separator: ",").compactMap { StreamCard(rawValue: String($0)) }) }

    /// `raw` with `card` shown or hidden.
    static func setHidden(_ card: StreamCard, _ hide: Bool, in raw: String) -> String {
        var set = hidden(raw)
        if hide { set.insert(card) } else { set.remove(card) }
        return allCases.filter(set.contains).map(\.rawValue).joined(separator: ",")
    }

    /// `card` moved to the place of `target`.
    static func move(_ card: StreamCard, to target: StreamCard, in order: [StreamCard]) -> [StreamCard] {
        guard card != target, let from = order.firstIndex(of: card), let to = order.firstIndex(of: target) else { return order }
        var order = order
        order.remove(at: from)
        order.insert(card, at: to)
        return order
    }
}

/// Grip ⠿ and drop target around one card; a blue line shows where a dragged card lands.
struct StreamCardTile<Content: View>: View {
    let card: StreamCard
    @Binding var orderRaw: String
    @Binding var hiddenRaw: String
    @ViewBuilder let content: Content
    @State private var hovering = false
    @State private var targeted = false

    private var order: [StreamCard] { StreamCard.order(orderRaw) }

    var body: some View {
        content
            .overlay(alignment: .topLeading) {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(Theme.tertiary)
                    .frame(width: 11, height: 18)
                    .contentShape(Rectangle())
                    .opacity(hovering ? 1 : 0)
                    .draggable(StreamCard.dragPrefix + card.rawValue) { Text(card.title).padding(6) }
                    .help("Ziehen, um die Kachel zu verschieben")
                    .padding(.top, 6)
            }
            .overlay(alignment: .top) {
                if targeted { Rectangle().fill(Theme.accent).frame(height: 2) }
            }
            .onHover { hovering = $0 }
            // right click anywhere on the card: move, hide, reset
            .contextMenu {
                Button("Nach oben", systemImage: "arrow.up") { shift(-1) }.disabled(order.first == card)
                Button("Nach unten", systemImage: "arrow.down") { shift(1) }.disabled(order.last == card)
                Divider()
                Button("„\(card.title)“ ausblenden", systemImage: "eye.slash") { hiddenRaw = StreamCard.setHidden(card, true, in: hiddenRaw) }
                Button("Standard wiederherstellen") { orderRaw = ""; hiddenRaw = "" }
            }
            .dropDestination(for: String.self) { items, _ in
                guard let s = items.first, s.hasPrefix(StreamCard.dragPrefix),
                      let dragged = StreamCard(rawValue: String(s.dropFirst(StreamCard.dragPrefix.count))) else { return false }
                orderRaw = StreamCard.encode(StreamCard.move(dragged, to: card, in: order))
                return true
            } isTargeted: { targeted = $0 }
    }

    private func shift(_ by: Int) {
        var o = order
        guard let i = o.firstIndex(of: card), o.indices.contains(i + by) else { return }
        o.swapAt(i, i + by)
        orderRaw = StreamCard.encode(o)
    }
}
