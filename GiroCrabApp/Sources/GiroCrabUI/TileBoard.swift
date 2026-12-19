import SwiftUI

/// Tiles on a 12-column grid that can be moved and sized at any time: the start page (docs/STARTSEITE_UI.md)
/// and the diagrams of the Auswertung (docs/AUSWERTUNG_UI.md).
enum TileBoardSpec {
    static let rowHeight: CGFloat = 46
    static let spacing: CGFloat = 8
    static let space = "tile.board"
    static var grid: HomeGridLayout { HomeGridLayout(rowHeight: rowHeight, spacing: spacing) }
}

struct TileBoard<Kind: BoardKind, Content: View>: View {
    /// The arrangement as it is stored (`BoardStore`).
    @Binding var raw: String
    let standard: [BoardTile<Kind>]
    var title: (Kind) -> String = { $0.title }
    var link: (Kind) -> HomeTileLink? = { _ in nil }
    @ViewBuilder let content: (BoardTile<Kind>) -> Content

    /// The tile under the finger: the others make room while it moves.
    @State private var move: TileMove?
    @State private var width: CGFloat = 900

    private struct TileMove: Equatable {
        let id: String
        /// Where in the tile it was taken.
        let grab: CGSize
        var location: CGPoint
        /// The order while moving; stored when the tile is let go.
        var order: [BoardTile<Kind>]
        /// The tile it changed places with last: not again before the pointer has left it.
        var lastTarget: String?
    }

    private var grid: HomeGridLayout { TileBoardSpec.grid }
    private var tiles: [BoardTile<Kind>] { move?.order ?? BoardStore.decode(raw, standard: standard) }
    private var shown: [BoardTile<Kind>] { tiles.filter { !$0.isHidden } }
    private func save(_ tiles: [BoardTile<Kind>]) {
        withAnimation(Motion.animation(.snappy(duration: 0.2))) { raw = BoardStore.encode(tiles) }
    }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geo in
                Color.clear.preference(key: BoardWidthKey.self, value: geo.size.width)
            }
            .frame(height: 0)
            let frames = grid.frames(shown.map(\.size), width: width)
            grid {
                ForEach(Array(shown.enumerated()), id: \.element.id) { i, tile in
                    tileView(tile, frame: frames[i]).homeSpan(tile.size)
                        .zIndex(move?.id == tile.id ? 1 : 0)
                }
            }
            .coordinateSpace(.named(TileBoardSpec.space))
        }
        .onPreferenceChange(BoardWidthKey.self) { width = $0 }
    }

    private func step(_ tile: BoardTile<Kind>, by offset: Int) {
        guard let i = tiles.firstIndex(where: { $0.id == tile.id }), tiles.indices.contains(i + offset) else { return }
        save(BoardStore.move(tile.id, to: tiles[i + offset].id, in: tiles))
    }

    private func tileView(_ tile: BoardTile<Kind>, frame: CGRect) -> some View {
        let moving = move.flatMap { $0.id == tile.id ? $0 : nil }
        return ZStack {
            if moving != nil {
                RoundedRectangle(cornerRadius: HomeTileLook.radius, style: .continuous)
                    .strokeBorder(Theme.tertiary, style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            }
            TileFrame(
                tile: tile,
                title: title(tile.kind),
                unit: CGSize(width: (width - TileBoardSpec.spacing * 11) / 12 + TileBoardSpec.spacing,
                             height: TileBoardSpec.rowHeight + TileBoardSpec.spacing),
                lifted: moving != nil,
                resize: { size in save(tiles.map { $0.id == tile.id ? BoardTile($0.kind, size, hidden: $0.hidden) : $0 }) },
                hide: { save(tiles.map { $0.id == tile.id ? BoardTile($0.kind, $0.size, hidden: true) : $0 }) },
                moved: { drag(tile, $0, frame: frame) }, dropped: drop,
                link: link(tile.kind)
            ) {
                content(tile)
            }
            .offset(moving.map { CGSize(width: $0.location.x - $0.grab.width - frame.minX,
                                        height: $0.location.y - $0.grab.height - frame.minY) } ?? .zero)
        }
        .accessibilityAction(named: Text("Nach vorn")) { step(tile, by: -1) }
        .accessibilityAction(named: Text("Nach hinten")) { step(tile, by: 1) }
    }

    private func drag(_ tile: BoardTile<Kind>, _ value: DragGesture.Value, frame: CGRect) {
        var m = move ?? TileMove(id: tile.id, grab: CGSize(width: value.startLocation.x - frame.minX, height: value.startLocation.y - frame.minY),
                                 location: value.location, order: tiles)
        guard m.id == tile.id else { return }
        m.location = value.location
        let visible = m.order.filter { !$0.isHidden }
        let frames = grid.frames(visible.map(\.size), width: width)
        let target = frames.firstIndex { $0.contains(value.location) }.map { visible[$0].id }
        if let target, target != tile.id, target != m.lastTarget {
            m.order = BoardStore.move(tile.id, to: target, in: m.order)
            m.lastTarget = target
            withAnimation(Motion.animation(.snappy(duration: 0.2))) { move = m }
        } else {
            if target != m.lastTarget { m.lastTarget = nil }
            move = m
        }
    }

    private func drop() {
        guard let m = move else { return }
        withAnimation(Motion.animation(.snappy(duration: 0.2))) {
            raw = BoardStore.encode(m.order)
            move = nil
        }
    }
}

/// „Anpassen“: which tiles are on the board, in which order.
struct BoardCustomizer<Kind: BoardKind, Extra: View>: View {
    @Binding var raw: String
    let standard: [BoardTile<Kind>]
    var title: LocalizedStringKey = "Was soll hier stehen?"
    let done: () -> Void
    @ViewBuilder let extra: Extra

    private var tiles: [BoardTile<Kind>] { BoardStore.decode(raw, standard: standard) }
    private func save(_ tiles: [BoardTile<Kind>]) {
        withAnimation(Motion.animation(.snappy(duration: 0.2))) { raw = BoardStore.encode(tiles) }
    }
    private func step(_ tile: BoardTile<Kind>, by offset: Int) {
        guard let i = tiles.firstIndex(where: { $0.id == tile.id }), tiles.indices.contains(i + offset) else { return }
        save(BoardStore.move(tile.id, to: tiles[i + offset].id, in: tiles))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).appFont(.headline).padding(.bottom, 8)
            ForEach(tiles) { tile in
                Divider()
                HStack(spacing: 8) {
                    GripDots()
                    Toggle(isOn: Binding(get: { !tile.isHidden }, set: { on in
                        save(tiles.map { $0.id == tile.id ? BoardTile($0.kind, $0.size, hidden: on ? nil : true) : $0 })
                    })) {
                        Text(tile.kind.title).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .toggleStyle(.switch)
                    #if os(macOS)
                    .controlSize(.mini)
                    #endif
                }
                .frame(minHeight: 32)
                .contentShape(Rectangle())
                .draggable(tile.id)
                .dropDestination(for: String.self) { items, _ in
                    guard let id = items.first, Kind(rawValue: id) != nil else { return false }
                    save(BoardStore.move(id, to: tile.id, in: tiles))
                    return true
                }
                .accessibilityAction(named: Text("Nach oben")) { step(tile, by: -1) }
                .accessibilityAction(named: Text("Nach unten")) { step(tile, by: 1) }
            }
            Divider().padding(.bottom, 4)
            extra
            HStack {
                Button("Auf Standard zurücksetzen") { save(standard) }.macLinkButton()
                Spacer()
                Button("Fertig", action: done).keyboardShortcut(.defaultAction)
            }
            .padding(.top, 8)
        }
        .appFont(.body)
        .padding(14)
        .frame(width: 320)
    }
}

private struct BoardWidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 900
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

enum HomeTileLook { static let radius: CGFloat = 9 }

struct HomeTileLink {
    let title: String
    let action: () -> Void
}

/// Six small dots: what can be taken and moved.
private struct GripDots: View {
    var body: some View {
        HStack(spacing: 2.5) {
            ForEach(0..<2, id: \.self) { _ in
                VStack(spacing: 2.5) { ForEach(0..<3, id: \.self) { _ in Circle().frame(width: 2, height: 2) } }
            }
        }
        .foregroundStyle(Theme.tertiary)
        .frame(width: 10, height: 14)
        .contentShape(Rectangle())
        .accessibilityHidden(true)
    }
}

/// The frame every tile shares: the title line moves it, the corner mark sizes it, a right click does both and hides it.
private struct TileFrame<Kind: BoardKind, Content: View>: View {
    let tile: BoardTile<Kind>
    let title: String
    /// One grid column / row including the gap.
    let unit: CGSize
    let lifted: Bool
    let resize: (HomeTileSize) -> Void
    let hide: () -> Void
    let moved: (DragGesture.Value) -> Void
    let dropped: () -> Void
    let link: HomeTileLink?
    @ViewBuilder let content: Content
    @State private var sizing: CGSize?

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: HomeTileLook.radius, style: .continuous) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                HStack(spacing: 6) {
                    GripDots()
                    Text(title).appFont(.body, weight: .semibold).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .named(TileBoardSpec.space))
                    .onChanged(moved).onEnded { _ in dropped() })
                .help("Ziehen, um den Kasten zu verschieben")
                if let link {
                    Button(action: link.action) {
                        HStack(spacing: 3) {
                            Text(link.title)
                            Image(systemName: "chevron.right").font(.system(size: 8, weight: .semibold))
                        }
                        .appFont(.callout).foregroundStyle(Theme.secondary).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            content
                // a tile never grows over its place, whatever is in it
                .frame(minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .clipped()
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(shape.fill(Theme.card))
        .overlay(shape.strokeBorder(lifted ? Theme.accent : Theme.border, lineWidth: lifted ? 1.5 : 1))
        .shadow(color: .black.opacity(lifted ? 0.25 : 0), radius: 10, y: 4)
        .overlay(alignment: .bottomTrailing) { corner }
        .overlay(alignment: .topLeading) {
            if let sizing {
                shape.strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    .frame(width: sizing.width, height: sizing.height)
                    .allowsHitTesting(false)
            }
        }
        .contextMenu {
            Picker("Größe", selection: Binding(get: { tile.size }, set: resize)) {
                ForEach(tile.kind.sizes) { s in Text(s.title).tag(s) }
            }
            Divider()
            Button("Ausblenden", systemImage: "eye.slash", action: hide)
        }
    }

    private var corner: some View {
        Path { p in
            p.move(to: CGPoint(x: 7, y: 0))
            p.addLine(to: CGPoint(x: 7, y: 4))
            p.addQuadCurve(to: CGPoint(x: 4, y: 7), control: CGPoint(x: 7, y: 7))
            p.addLine(to: CGPoint(x: 0, y: 7))
        }
        .stroke(Theme.tertiary, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
        .frame(width: 8, height: 8)
        .frame(width: 20, height: 20)
        .contentShape(Rectangle())
        .gesture(DragGesture(coordinateSpace: .global)
            .onChanged { v in
                let w = CGFloat(tile.size.columns) * unit.width - TileBoardSpec.spacing + v.translation.width
                let h = CGFloat(tile.size.rows) * unit.height - TileBoardSpec.spacing + v.translation.height
                sizing = CGSize(width: max(w, 60), height: max(h, 40))
            }
            .onEnded { v in
                sizing = nil
                let cols = Double(tile.size.columns) + v.translation.width / unit.width
                let rows = Double(tile.size.rows) + v.translation.height / unit.height
                if let s = HomeTileSize.nearest(columns: cols, rows: rows, in: tile.kind.sizes), s != tile.size { resize(s) }
            })
        .help("Ziehen, um die Größe zu ändern")
        .accessibilityHidden(true)
    }
}
