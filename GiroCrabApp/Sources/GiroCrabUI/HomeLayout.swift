import SwiftUI

/// The kinds of tiles on the start page „Übersicht“ (docs/STARTSEITE_UI.md).
enum HomeTileKind: String, Codable, CaseIterable, Identifiable {
    case available, month, lowest, newBookings, cancellations, dueThisWeek, budgets, hints, wealth
    case emergency, loan, afford, yearReview
    var id: String { rawValue }

    var title: String {
        switch self {
        case .available: String(localized: "Verfügbar")
        case .month: String(localized: "Diesen Monat")
        case .lowest: String(localized: "Kontostand und Prognose")
        case .newBookings: String(localized: "Neue Umsätze")
        case .cancellations: String(localized: "Kündigung bald fällig")
        case .dueThisWeek: String(localized: "Diese Woche fällig")
        case .budgets: String(localized: "Budgets")
        case .hints: String(localized: "Hinweise")
        case .wealth: String(localized: "Vermögen")
        case .emergency: String(localized: "Notfallmappe")
        case .loan: String(localized: "Darlehen")
        case .afford: String(localized: "Kann ich mir das leisten?")
        case .yearReview: String(localized: "Jahresrückblick")
        }
    }

    var symbol: String {
        switch self {
        case .available: "eurosign.circle"
        case .month: "calendar"
        case .lowest: "chart.line.downtrend.xyaxis"
        case .newBookings: "tray.full"
        case .cancellations: "bell"
        case .dueThisWeek: "calendar.badge.clock"
        case .budgets: "gauge.with.dots.needle.33percent"
        case .hints: "lightbulb"
        case .wealth: "chart.pie"
        case .emergency: "cross.case"
        case .loan: "building.columns"
        case .afford: "cart"
        case .yearReview: "sparkles"
        }
    }

    /// The sizes that make sense for this kind (first = the one a new tile gets).
    var sizes: [HomeTileSize] {
        switch self {
        case .available, .month: [.small, .medium, .wide]
        case .lowest: [.medium, .wide, .large, .full]
        case .newBookings: [.medium, .tall, .wide, .large]
        case .cancellations, .dueThisWeek, .budgets: [.medium, .tall, .wide]
        case .hints: [.small, .medium, .wide]
        case .wealth: [.medium, .wide, .large]
        case .emergency: [.small, .medium]
        case .loan: [.medium, .wide, .large]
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

/// One tile on the start page. Several tiles of the same kind are allowed.
struct HomeTile: Codable, Equatable, Identifiable {
    var id: String = UUID().uuidString
    var kind: HomeTileKind
    var size: HomeTileSize

    init(_ kind: HomeTileKind, _ size: HomeTileSize? = nil) {
        self.kind = kind
        self.size = size ?? kind.sizes[0]
    }
}

/// The stored arrangement of the start page (`home.layout`, JSON).
enum HomeLayoutStore {
    static let key = "home.layout"
    static let atLaunchKey = "home.atLaunch"
    /// What the grip ⠿ drags (the tile id after it), so other drops are ignored.
    static let dragPrefix = "girocrab-home-tile:"

    /// Balance and forecast first (it also shows what is available today), every figure once.
    static let standard: [HomeTile] = [
        HomeTile(.lowest, .wide), HomeTile(.month, .small), HomeTile(.hints, .small),
        HomeTile(.newBookings, .wide), HomeTile(.dueThisWeek, .medium),
        HomeTile(.cancellations, .medium), HomeTile(.budgets, .medium), HomeTile(.wealth, .medium),
        HomeTile(.emergency, .small),
    ]

    static func decode(_ raw: String) -> [HomeTile] {
        guard !raw.isEmpty, let data = raw.data(using: .utf8),
              let tiles = try? JSONDecoder().decode([HomeTile].self, from: data) else { return standard }
        // a stored size the kind no longer offers falls back to its first one
        return tiles.map { t in
            var t = t
            if !t.kind.sizes.contains(t.size) { t.size = t.kind.sizes[0] }
            return t
        }
    }

    static func encode(_ tiles: [HomeTile]) -> String {
        (try? JSONEncoder().encode(tiles)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }

    /// Moves `id` to the place of `target` (before it; after it when moving down).
    static func move(_ id: String, to target: String, in tiles: [HomeTile]) -> [HomeTile] {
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
        if width < 1100 { return size.columns >= 8 ? 12 : 6 }
        return size.columns
    }

    private func spans(_ subviews: Subviews, width: CGFloat) -> [(columns: Int, rows: Int)] {
        subviews.map { let s = $0[HomeSpanKey.self]; return (Self.columns(s, width: width), s.rows) }
    }

    func columnWidth(_ width: CGFloat) -> CGFloat { max((width - spacing * 11) / 12, 1) }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 900
        let s = spans(subviews, width: width)
        let rows = HomeGrid.rowCount(s, spots: HomeGrid.place(s))
        return CGSize(width: width, height: rows == 0 ? 0 : CGFloat(rows) * rowHeight + CGFloat(rows - 1) * spacing)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let s = spans(subviews, width: bounds.width)
        let col = columnWidth(bounds.width)
        for (i, spot) in HomeGrid.place(s).enumerated() {
            let w = CGFloat(s[i].columns) * col + CGFloat(s[i].columns - 1) * spacing
            let h = CGFloat(s[i].rows) * rowHeight + CGFloat(s[i].rows - 1) * spacing
            subviews[i].place(
                at: CGPoint(x: bounds.minX + CGFloat(spot.column) * (col + spacing),
                            y: bounds.minY + CGFloat(spot.row) * (rowHeight + spacing)),
                proposal: ProposedViewSize(width: w, height: h)
            )
        }
    }
}
