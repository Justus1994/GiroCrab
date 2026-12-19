import SwiftUI

/// What a board of tiles needs to know of its kinds (start page, diagrams of the Auswertung).
protocol BoardKind: Codable, CaseIterable, Hashable, Identifiable, RawRepresentable where RawValue == String, AllCases == [Self] {
    var title: String { get }
    /// The sizes that make sense for this kind (first = the one a new tile gets).
    var sizes: [HomeTileSize] { get }
}

/// The kinds of tiles on the start page „Übersicht“ (docs/STARTSEITE_UI.md).
enum HomeTileKind: String, BoardKind {
    case lowest, month, hints, dueThisWeek, budgets, wealth, loan, afford, yearReview
    var id: String { rawValue }

    var title: String {
        switch self {
        case .lowest: String(localized: "Verfügbar")
        case .month: String(localized: "Monat")
        case .hints: String(localized: "Zu erledigen")
        case .dueThisWeek: String(localized: "Als Nächstes")
        case .budgets: String(localized: "Budgets")
        case .wealth: String(localized: "Vermögen")
        case .loan: String(localized: "Darlehen")
        case .afford: String(localized: "Kann ich mir das leisten?")
        case .yearReview: String(localized: "Jahresrückblick")
        }
    }

    /// Kinds of earlier versions that are part of another tile now.
    static let merged: [String: HomeTileKind] = [
        "available": .lowest, "newBookings": .hints, "emergency": .hints, "cancellations": .dueThisWeek,
    ]

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        guard let kind = HomeTileKind(rawValue: raw) ?? Self.merged[raw] else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: raw))
        }
        self = kind
    }

    /// The sizes that make sense for this kind (first = the one a new tile gets).
    var sizes: [HomeTileSize] {
        switch self {
        case .lowest: [.large, .wide, .medium, .full]
        case .month: [.tall, .medium, .wide]
        case .hints: [.medium, .wide]
        case .dueThisWeek, .budgets: [.medium, .tall, .wide]
        case .wealth, .loan: [.medium, .wide, .large]
        case .afford: [.medium, .wide]
        case .yearReview: [.medium, .wide, .full]
        }
    }
}

/// Fixed tile sizes on a 12-column grid, like widgets: columns × rows.
enum HomeTileSize: String, Codable, CaseIterable, Identifiable {
    case small, medium, tall, wide, large, full
    var id: String { rawValue }

    var columns: Int {
        switch self {
        case .small, .medium, .tall: 4
        case .wide, .large: 8
        case .full: 12
        }
    }

    var rows: Int {
        switch self {
        case .small: 2
        case .medium, .wide, .full: 4
        case .tall, .large: 6
        }
    }

    var title: String {
        switch self {
        case .small: String(localized: "Klein")
        case .medium: String(localized: "Mittel")
        case .tall: String(localized: "Hoch")
        case .wide: String(localized: "Breit")
        case .large: String(localized: "Groß")
        case .full: String(localized: "Ganze Breite")
        }
    }

    /// Of `allowed`, the size closest to `columns` × `rows` (dragging a tile's corner snaps to it).
    static func nearest(columns: Double, rows: Double, in allowed: [HomeTileSize]) -> HomeTileSize? {
        allowed.min { a, b in
            let da = pow(Double(a.columns) - columns, 2) + pow(Double(a.rows) - rows, 2)
            let db = pow(Double(b.columns) - columns, 2) + pow(Double(b.rows) - rows, 2)
            return da < db
        }
    }
}

typealias HomeTile = BoardTile<HomeTileKind>

/// One tile on a board, at most one of each kind; a hidden one keeps its place and size.
struct BoardTile<Kind: BoardKind>: Codable, Equatable, Identifiable {
    var id: String
    var kind: Kind
    var size: HomeTileSize
    /// Optional: layouts of earlier versions have no such value.
    var hidden: Bool?
    var isHidden: Bool { hidden ?? false }

    init(_ kind: Kind, _ size: HomeTileSize? = nil, hidden: Bool? = nil) {
        id = kind.rawValue
        self.kind = kind
        self.size = size ?? kind.sizes[0]
        self.hidden = hidden
    }
}

/// The stored arrangement of the start page (`home.layout`, JSON).
enum HomeLayoutStore {
    static let key = "home.layout"
    static let atLaunchKey = "home.atLaunch"

    /// Every figure once: the balance with its forecast, the month, what is to do, what comes next, the budgets.
    static let standard: [HomeTile] = [
        HomeTile(.lowest), HomeTile(.month), HomeTile(.hints), HomeTile(.dueThisWeek), HomeTile(.budgets),
        HomeTile(.wealth, hidden: true), HomeTile(.loan, hidden: true), HomeTile(.afford, hidden: true),
        HomeTile(.yearReview, hidden: true),
    ]

    static func decode(_ raw: String) -> [HomeTile] { BoardStore.decode(raw, standard: standard) }
    static func encode(_ tiles: [HomeTile]) -> String { BoardStore.encode(tiles) }
    static func move(_ id: String, to target: String, in tiles: [HomeTile]) -> [HomeTile] { BoardStore.move(id, to: target, in: tiles) }
}

/// A stored arrangement (JSON) of any board.
enum BoardStore {
    static func decode<Kind: BoardKind>(_ raw: String, standard: [BoardTile<Kind>]) -> [BoardTile<Kind>] {
        guard !raw.isEmpty, let data = raw.data(using: .utf8),
              let tiles = try? JSONDecoder().decode([BoardTile<Kind>].self, from: data) else { return standard }
        var seen = Set<Kind>()
        let known = tiles.filter { seen.insert($0.kind).inserted }.map { t in
            // a stored size the kind no longer offers falls back to its first one
            BoardTile(t.kind, t.kind.sizes.contains(t.size) ? t.size : nil, hidden: t.hidden)
        }
        return known + Kind.allCases.filter { !seen.contains($0) }.map { BoardTile($0, hidden: true) }
    }

    static func encode<Kind: BoardKind>(_ tiles: [BoardTile<Kind>]) -> String {
        (try? JSONEncoder().encode(tiles)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }

    /// Moves `id` to the place of `target` (before it; after it when moving down).
    static func move<Kind: BoardKind>(_ id: String, to target: String, in tiles: [BoardTile<Kind>]) -> [BoardTile<Kind>] {
        guard id != target, let from = tiles.firstIndex(where: { $0.id == id }),
              let to = tiles.firstIndex(where: { $0.id == target }) else { return tiles }
        var tiles = tiles
        let tile = tiles.remove(at: from)
        tiles.insert(tile, at: to)
        return tiles
    }
}

/// Places tiles in order on a grid of `columns` columns: each tile takes the first free spot
/// (top to bottom, left to right) where it fits, so small tiles fill the gaps next to large ones.
enum HomeGrid {
    struct Spot: Equatable { let column: Int; let row: Int }

    static func place(_ spans: [(columns: Int, rows: Int)], columns: Int = 12) -> [Spot] {
        var used: [[Bool]] = []
        func free(_ c: Int, _ r: Int, _ w: Int, _ h: Int) -> Bool {
            for y in r..<(r + h) where y < used.count {
                for x in c..<(c + w) where used[y][x] { return false }
            }
            return true
        }
        return spans.map { span in
            let w = min(max(span.columns, 1), columns), h = max(span.rows, 1)
            var row = 0
            while true {
                for c in 0...(columns - w) where free(c, row, w, h) {
                    while used.count < row + h { used.append(Array(repeating: false, count: columns)) }
                    for y in row..<(row + h) { for x in c..<(c + w) { used[y][x] = true } }
                    return Spot(column: c, row: row)
                }
                row += 1
            }
        }
    }

    static func rowCount(_ spans: [(columns: Int, rows: Int)], spots: [Spot]) -> Int {
        zip(spans, spots).map { $1.row + $0.rows }.max() ?? 0
    }
}

private struct HomeSpanKey: LayoutValueKey {
    static let defaultValue = HomeTileSize.medium
}

extension View {
    func homeSpan(_ size: HomeTileSize) -> some View { layoutValue(key: HomeSpanKey.self, value: size) }
}

/// Lays out the start page tiles on the 12-column grid (`HomeGrid`).
struct HomeGridLayout: Layout {
    var rowHeight: CGFloat
    var spacing: CGFloat

    /// The columns a size takes at this width: a narrow iPad gives small tiles half the width
    /// (two in a row), a phone gives every tile the whole width.
    static func columns(_ size: HomeTileSize, width: CGFloat) -> Int {
        if width < 560 { return 12 }
        if width < 840 { return size.columns >= 8 ? 12 : 6 }
        return size.columns
    }

    private func spans(_ subviews: Subviews, width: CGFloat) -> [(columns: Int, rows: Int)] {
        subviews.map { let s = $0[HomeSpanKey.self]; return (Self.columns(s, width: width), s.rows) }
    }

    func columnWidth(_ width: CGFloat) -> CGFloat { max((width - spacing * 11) / 12, 1) }

    /// Where each size lands, from the top left corner of the grid.
    func frames(_ sizes: [HomeTileSize], width: CGFloat) -> [CGRect] {
        let s = sizes.map { (columns: Self.columns($0, width: width), rows: $0.rows) }
        let col = columnWidth(width)
        return HomeGrid.place(s).enumerated().map { i, spot in
            CGRect(x: CGFloat(spot.column) * (col + spacing), y: CGFloat(spot.row) * (rowHeight + spacing),
                   width: CGFloat(s[i].columns) * col + CGFloat(s[i].columns - 1) * spacing,
                   height: CGFloat(s[i].rows) * rowHeight + CGFloat(s[i].rows - 1) * spacing)
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 900
        let s = spans(subviews, width: width)
        let rows = HomeGrid.rowCount(s, spots: HomeGrid.place(s))
        return CGSize(width: width, height: rows == 0 ? 0 : CGFloat(rows) * rowHeight + CGFloat(rows - 1) * spacing)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (i, f) in frames(subviews.map { $0[HomeSpanKey.self] }, width: bounds.width).enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + f.minX, y: bounds.minY + f.minY),
                              proposal: ProposedViewSize(width: f.width, height: f.height))
        }
    }
}
