import SwiftUI
import Charts
import GiroCrabCore

/// The start page „Übersicht“: tiles on a 12-column grid that can be moved and sized at any time (docs/STARTSEITE_UI.md).
struct HomeView: View {
    @Environment(AppModel.self) private var model
    @AppStorage(HomeLayoutStore.key) private var layoutRaw = ""
    #if os(iOS)
    @AppStorage(HomeLayoutStore.atLaunchKey) private var atLaunch = true
    #endif
    @State private var data = HomeData()
    @State private var customizing = false
    @State private var loanPlanned: HomeData.Loan?
    /// The tile under the finger: the others make room while it moves.
    @State private var move: TileMove?
    @State private var width: CGFloat = 900

    static let rowHeight: CGFloat = 46
    static let spacing: CGFloat = 8
    static let space = "home.grid"

    struct TileMove: Equatable {
        let id: String
        /// Where in the tile it was taken.
        let grab: CGSize
        var location: CGPoint
        /// The order while moving; stored when the tile is let go.
        var order: [HomeTile]
        /// The tile it changed places with last: not again before the pointer has left it.
        var lastTarget: String?
    }

    private var grid: HomeGridLayout { HomeGridLayout(rowHeight: Self.rowHeight, spacing: Self.spacing) }
    private var tiles: [HomeTile] { move?.order ?? HomeLayoutStore.decode(layoutRaw) }
    private var shown: [HomeTile] { tiles.filter { !$0.isHidden } }
    private func save(_ tiles: [HomeTile]) {
        withAnimation(Motion.animation(.snappy(duration: 0.2))) { layoutRaw = HomeLayoutStore.encode(tiles) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                GeometryReader { geo in
                    Color.clear.preference(key: HomeWidthKey.self, value: geo.size.width)
                }
                .frame(height: 0)
                let frames = grid.frames(shown.map(\.size), width: width)
                grid {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { i, tile in
                        tileView(tile, frame: frames[i]).homeSpan(tile.size)
                            .zIndex(move?.id == tile.id ? 1 : 0)
                    }
                }
                .coordinateSpace(.named(Self.space))
            }
            .padding(20)
        }
        .onPreferenceChange(HomeWidthKey.self) { width = $0 }
        .task(id: "\(model.totalsVersion)#\(model.newCount)#\(model.liquidBalance)#\(model.categoriesVersionKey)") {
            model.ensureSubscriptionsLoaded()
            if let d = await model.loadHomeData() { data = d }
        }
        .capturableSheet(item: $loanPlanned) { LoanPlannerSheet(loan: $0) }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("Übersicht").appFont(.title2, weight: .semibold)
            Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide))).appFont(.callout).foregroundStyle(Theme.secondary)
            Spacer()
            Button("Anpassen") { customizing = true }
                .capturablePopover(isPresented: $customizing, arrowEdge: .bottom) { customizePopover }
        }
    }

    // MARK: - Customizing

    private var customizePopover: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Was soll hier stehen?").appFont(.headline).padding(.bottom, 8)
            ForEach(tiles) { tile in
                Divider()
                HStack(spacing: 8) {
                    GripDots()
                    Toggle(isOn: Binding(get: { !tile.isHidden }, set: { on in
                        save(tiles.map { $0.id == tile.id ? HomeTile($0.kind, $0.size, hidden: on ? nil : true) : $0 })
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
                    guard let id = items.first, HomeTileKind(rawValue: id) != nil else { return false }
                    save(HomeLayoutStore.move(id, to: tile.id, in: tiles))
                    return true
                }
                .accessibilityAction(named: Text("Nach oben")) { step(tile, by: -1) }
                .accessibilityAction(named: Text("Nach unten")) { step(tile, by: 1) }
            }
            Divider().padding(.bottom, 4)
            #if os(iOS)
            // the Mac has it in Einstellungen › Allgemein
            Toggle(isOn: $atLaunch) { Text("Beim Start zeigen").frame(maxWidth: .infinity, alignment: .leading) }
                .toggleStyle(.switch)
                .frame(minHeight: 32)
            #endif
            HStack {
                Button("Auf Standard zurücksetzen") { save(HomeLayoutStore.standard) }.macLinkButton()
                Spacer()
                Button("Fertig") { customizing = false }.keyboardShortcut(.defaultAction)
            }
            .padding(.top, 8)
        }
        .appFont(.body)
        .padding(14)
        .frame(width: 320)
    }

    private func step(_ tile: HomeTile, by offset: Int) {
        guard let i = tiles.firstIndex(where: { $0.id == tile.id }), tiles.indices.contains(i + offset) else { return }
        save(HomeLayoutStore.move(tile.id, to: tiles[i + offset].id, in: tiles))
    }

    // MARK: - Tiles

    private func tileView(_ tile: HomeTile, frame: CGRect) -> some View {
        let moving = move.flatMap { $0.id == tile.id ? $0 : nil }
        return ZStack {
            if moving != nil {
                RoundedRectangle(cornerRadius: HomeTileLook.radius, style: .continuous)
                    .strokeBorder(Theme.tertiary, style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            }
            HomeTileFrame(
                tile: tile,
                title: tile.kind == .month ? Date().formatted(.dateTime.month(.wide)) : tile.kind.title,
                unit: CGSize(width: (width - Self.spacing * 11) / 12 + Self.spacing, height: Self.rowHeight + Self.spacing),
                lifted: moving != nil,
                resize: { size in save(tiles.map { $0.id == tile.id ? HomeTile($0.kind, size, hidden: $0.hidden) : $0 }) },
                hide: { save(tiles.map { $0.id == tile.id ? HomeTile($0.kind, $0.size, hidden: true) : $0 }) },
                moved: { drag(tile, $0, frame: frame) }, dropped: drop,
                link: link(tile)
            ) {
                content(tile)
            }
            .offset(moving.map { CGSize(width: $0.location.x - $0.grab.width - frame.minX,
                                        height: $0.location.y - $0.grab.height - frame.minY) } ?? .zero)
        }
        .accessibilityAction(named: Text("Nach vorn")) { step(tile, by: -1) }
        .accessibilityAction(named: Text("Nach hinten")) { step(tile, by: 1) }
    }

    private func drag(_ tile: HomeTile, _ value: DragGesture.Value, frame: CGRect) {
        var m = move ?? TileMove(id: tile.id, grab: CGSize(width: value.startLocation.x - frame.minX, height: value.startLocation.y - frame.minY),
                                 location: value.location, order: tiles)
        guard m.id == tile.id else { return }
        m.location = value.location
        let visible = m.order.filter { !$0.isHidden }
        let frames = grid.frames(visible.map(\.size), width: width)
        let target = frames.firstIndex { $0.contains(value.location) }.map { visible[$0].id }
        if let target, target != tile.id, target != m.lastTarget {
            m.order = HomeLayoutStore.move(tile.id, to: target, in: m.order)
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
            layoutRaw = HomeLayoutStore.encode(m.order)
            move = nil
        }
    }

    private func link(_ tile: HomeTile) -> HomeTileLink? {
        switch tile.kind {
        #if os(macOS)
        case .month: HomeTileLink(title: String(localized: "Auswertung")) { model.open(.analysis) }
        #endif
        case .dueThisWeek: HomeTileLink(title: String(localized: "Geplant")) { model.selectFromSidebar(.planned) }
        case .wealth: HomeTileLink(title: String(localized: "Vermögen")) { model.selectFromSidebar(.wealth) }
        default: nil
        }
    }

    @ViewBuilder
    private func content(_ tile: HomeTile) -> some View {
        let size = tile.size
        switch tile.kind {
        case .lowest: AvailableTile(points: data.forecast, dailyCents: data.dailyCents)
        case .month: MonthTile(data: data, months: size.rows >= 6 ? 3 : 0)
        case .dueThisWeek: NextTile(data: data, limit: size.rows >= 6 ? 9 : 5)
        case .budgets: BudgetsTile(budgets: Array(data.budgets.sorted { $0.share > $1.share }.prefix(size.rows >= 6 ? 7 : 4)))
        case .hints: ToDoTile()
        case .wealth: WealthTile(summary: WealthSummary(accounts: model.allAccounts))
        case .loan: LoansTile(loans: data.loans, plan: { loanPlanned = $0 })
        case .afford: AffordTile(data: data, balance: model.liquidBalance)
        case .yearReview: YearReviewTile(data: data)
        }
    }
}

private struct HomeWidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 900
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

extension AppModel {
    /// Changes whenever categories (and their budgets) are reloaded.
    var categoriesVersionKey: Int { categories.reduce(0) { $0 &+ Int($1.budgetCents ?? 0) &+ Int($1.id) } }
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
private struct HomeTileFrame<Content: View>: View {
    let tile: HomeTile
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
                .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .named(HomeView.space))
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
                let w = CGFloat(tile.size.columns) * unit.width - HomeView.spacing + v.translation.width
                let h = CGFloat(tile.size.rows) * unit.height - HomeView.spacing + v.translation.height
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

// MARK: - Tile contents

private struct BigNumber: View {
    let cents: Int64
    let caption: String
    var detail: String? = nil
    var signed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(signed && cents > 0 ? "+" + Money.format(cents) : Money.format(cents))
                .appFont(.title2, weight: .semibold, monospacedDigit: true)
                .foregroundStyle(signed ? (cents >= 0 ? Theme.inflow : Theme.outflow) : Theme.outflow)
                .sensitive(.amounts)
            Text(caption).appFont(.caption).foregroundStyle(Theme.secondary).lineLimit(1)
            if let detail { Text(detail).appFont(.caption).foregroundStyle(Theme.secondary).sensitive(.amounts) }
        }
    }
}

private struct AmountLine: View {
    let title: String
    let cents: Int64
    let tint: Color
    init(_ title: String, _ cents: Int64, tint: Color) { self.title = title; self.cents = cents; self.tint = tint }

    var body: some View {
        HStack {
            Text(title).foregroundStyle(Theme.secondary)
            Spacer()
            Text(Money.format(cents)).foregroundStyle(tint).sensitive(.amounts).fixedSize()
        }
        .appFont(.callout, monospacedDigit: true)
    }
}

/// Today's balance, the last weeks and the forecast (dashed) with its lowest day, as in the header chart.
private struct AvailableTile: View {
    @Environment(AppModel.self) private var model
    let points: [ForecastData.Point]
    let dailyCents: Int64

    var body: some View {
        let low = ForecastData.lowest(points)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Text(Money.format(model.liquidBalance)).appFont(.largeTitle, weight: .semibold, monospacedDigit: true)
                    .foregroundStyle(Theme.text).lineLimit(1).fixedSize().sensitive(.amounts)
                    .help("auf Giro- und Tagesgeldkonten")
                Spacer(minLength: 0)
                if let low {
                    VStack(alignment: .trailing, spacing: 1) {
                        (Text("Tiefster Stand ") + Text(Money.format(low.cents)).fontWeight(.semibold)
                            .foregroundStyle(low.cents < 0 ? Theme.warning : Theme.text))
                            .monospacedDigit().sensitive(.amounts)
                        Text("erwartet am \(DateText.medium(low.day))")
                    }
                    .appFont(.callout).foregroundStyle(Theme.secondary)
                    .help("Feste Zahlungen plus Alltagsausgaben der letzten 90 Tage")
                }
            }
            if points.isEmpty {
                Text("Keine Prognose ohne Kontostand.").appFont(.callout).foregroundStyle(Theme.secondary)
            } else {
                // the last eight weeks, then the forecast in a good third of the width
                BalanceChart(points: Array(model.history.suffix(56)), forecast: points,
                             showsBand: false, showsLowest: true, forecastShare: 0.4, followsList: false)
                    .sensitive(.amounts)
            }
        }
    }
}

/// One line of a tile with a hairline below it.
private struct TileRow<Content: View>: View {
    var last = false
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 8) { content }
            .appFont(.callout)
            .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
            .overlay(alignment: .bottom) { if !last { Divider() } }
            .contentShape(Rectangle())
    }
}

private struct MonthTile: View {
    let data: HomeData
    /// Earlier months shown below; 0 = none (a low tile).
    let months: Int

    var body: some View {
        let left = data.monthIncome - data.monthSpent
        VStack(alignment: .leading, spacing: 0) {
            row(Text("Einnahmen"), Money.format(data.monthIncome), tint: Theme.inflow)
            row(Text("Ausgaben"), Money.format(-data.monthSpent), tint: Theme.outflow)
            row(Text("Übrig").fontWeight(.semibold), Money.format(left), tint: left >= 0 ? Theme.inflow : Theme.text, last: true)
            if months > 0, !data.recentMonths.isEmpty {
                Text("Übrig in den letzten Monaten").appFont(.caption).foregroundStyle(Theme.secondary)
                    .padding(.top, 14).padding(.bottom, 3)
                Divider()
                let shown = Array(data.recentMonths.prefix(months))
                ForEach(shown) { m in
                    row(Text(DateText.date(m.id + "-01")?.formatted(.dateTime.month(.wide)) ?? m.id), (m.leftCents > 0 ? "+" : "") + Money.format(m.leftCents), tint: Theme.text, last: m == shown.last)
                }
            }
        }
    }

    private func row(_ title: Text, _ amount: String, tint: Color, last: Bool = false) -> some View {
        TileRow(last: last) {
            title
            Spacer(minLength: 4)
            Text(amount).fontWeight(.medium).monospacedDigit().foregroundStyle(tint).fixedSize().sensitive(.amounts)
        }
    }
}

/// What waits for the user, each line leading there; only bookings without a category stand out.
private struct ToDoTile: View {
    @Environment(AppModel.self) private var model
    @AppStorage(EmergencyFolder.updatedKey) private var folderUpdated = ""

    var body: some View {
        let uncategorized = model.allAccounts.reduce(0) { $0 + Int($1.uncategorizedCount) }
        let folderDue = EmergencyFolder.isDue(folderUpdated)
        VStack(alignment: .leading, spacing: 0) {
            if uncategorized > 0 {
                line(uncategorized, Text(verbatim: model.uncategorizedLabel), strong: true, last: model.newCount == 0 && !folderDue) {
                    model.selectFromSidebar(.uncategorized)
                }
            }
            if model.newCount > 0 {
                line(Int(model.newCount), Text("Neue Umsätze"), last: !folderDue) { model.selectFromSidebar(.newBookings) }
            }
            if folderDue {
                line(1, folderUpdated.isEmpty ? Text("Notfallmappe anlegen") : Text("Notfallmappe auffrischen"), last: true) { model.showEmergencyFolder() }
            }
            if uncategorized == 0, model.newCount == 0, !folderDue {
                Label("Alles erledigt", systemImage: "checkmark.circle").appFont(.callout).foregroundStyle(Theme.secondary)
            }
        }
    }

    private func line(_ count: Int, _ title: Text, strong: Bool = false, last: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            TileRow(last: last) {
                Text(verbatim: "\(count)").appFont(.caption, weight: .semibold, monospacedDigit: true)
                    .foregroundStyle(strong ? Theme.onSignal : Theme.text)
                    .padding(.horizontal, 6).padding(.vertical, 1.5)
                    .frame(minWidth: 30)
                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(strong ? Theme.signal : Theme.neutralTile))
                title.lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold)).foregroundStyle(Theme.secondary)
            }
        }
        .buttonStyle(.plain)
    }
}

/// The payments that come next and the notice periods that end, in date order.
private struct NextTile: View {
    @Environment(AppModel.self) private var model
    let data: HomeData
    let limit: Int

    private struct Entry: Identifiable {
        let id: String
        let day: String
        let name: String
        /// nil: a notice period, `daysLeft` says when it ends.
        let cents: Int64?
        var daysLeft = 0
    }

    private var entries: [Entry] {
        let today = AnalysisRange.iso(Date(), .current)
        let payments = data.dueWithin(days: 30, today: today).enumerated().map { i, d in
            Entry(id: "\(i)#\(d.id)", day: d.day, name: d.name, cents: d.cents)
        }
        let notices = model.subscriptionItems.compactMap { item -> Entry? in
            guard let s = SubscriptionContract.status(item.details), let end = s.deadline, let days = s.daysToDeadline,
                  (0...60).contains(days), !s.ended, !s.deadlinePassed else { return nil }
            return Entry(id: "notice#\(item.name)", day: AnalysisRange.iso(end, .current), name: item.name, cents: nil, daysLeft: days)
        }
        .sorted { $0.daysLeft < $1.daysLeft }
        // the next notice period always has a place, even with many payments before it
        let first = payments.prefix(max(limit - min(notices.count, 2), 1))
        return (first + notices.prefix(limit - first.count)).sorted { $0.day < $1.day }
    }

    var body: some View {
        let entries = entries
        VStack(alignment: .leading, spacing: 0) {
            if entries.isEmpty { Text("In den nächsten Wochen ist nichts fällig.").appFont(.callout).foregroundStyle(Theme.secondary) }
            ForEach(entries) { e in
                TileRow(last: e.id == entries.last?.id) {
                    Text(DateText.date(e.day)?.formatted(.dateTime.day().month(.defaultDigits)) ?? e.day)
                        .monospacedDigit().foregroundStyle(Theme.secondary).fixedSize().frame(minWidth: 42, alignment: .leading)
                    Text(e.cents == nil ? String(localized: "\(e.name): Frist endet") : e.name).lineLimit(1).sensitive()
                        .foregroundStyle(e.cents == nil ? Theme.secondary : Theme.text)
                    Spacer(minLength: 4)
                    if let cents = e.cents {
                        Text(Money.format(cents)).monospacedDigit().foregroundStyle(cents >= 0 ? Theme.inflow : Theme.outflow)
                            .sensitive(.amounts).fixedSize()
                    } else {
                        Text(e.daysLeft == 0 ? String(localized: "heute") : String(localized: "in \(e.daysLeft) Tagen"))
                            .foregroundStyle(e.daysLeft <= 14 ? Theme.warning : Theme.secondary).fixedSize()
                    }
                }
            }
        }
    }
}

private struct BudgetsTile: View {
    let budgets: [HomeData.Budget]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if budgets.isEmpty {
                Text("Noch keine Budgets.").appFont(.callout).foregroundStyle(Theme.secondary)
                Text("Ein Budget legst du per Rechtsklick auf eine Kategorie fest.").appFont(.caption).foregroundStyle(Theme.tertiary)
            }
            ForEach(budgets) { b in
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(b.name).lineLimit(1).sensitive(.labels)
                        Spacer()
                        Text("\(Money.format(b.spentCents)) von \(Money.format(b.budgetCents))")
                            .monospacedDigit().foregroundStyle(Theme.secondary).sensitive(.amounts).fixedSize()
                    }
                    .appFont(.callout)
                    Capsule().fill(Theme.neutralTile).frame(height: 5)
                        .overlay(alignment: .leading) {
                            GeometryReader { geo in
                                Capsule().fill(b.share > 1 ? Theme.warning : Theme.inflow).frame(width: geo.size.width * min(b.share, 1))
                            }
                        }
                        .sensitive(.amounts)
                        .accessibilityHidden(true)
                }
            }
        }
    }
}

private struct WealthTile: View {
    @Environment(AppModel.self) private var model
    let summary: WealthSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            BigNumber(cents: summary.netCents, caption: String(localized: "Vermögen abzüglich Schulden"))
            AmountLine(String(localized: "Geld"), summary.cashCents, tint: Theme.outflow)
            AmountLine(String(localized: "Anlagen"), summary.assetsCents, tint: Theme.outflow)
            if summary.liabilitiesCents != 0 { AmountLine(String(localized: "Schulden"), summary.liabilitiesCents, tint: Theme.outflow) }
        }
    }
}

private struct LoansTile: View {
    let loans: [HomeData.Loan]
    let plan: (HomeData.Loan) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if loans.isEmpty {
                Text("Kein Darlehen eingetragen.").appFont(.callout).foregroundStyle(Theme.secondary)
                Text("Darlehen legst du als Konto „Darlehen“ an.").appFont(.caption).foregroundStyle(Theme.tertiary)
            }
            ForEach(loans) { l in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(l.name).lineLimit(1).sensitive()
                        Spacer()
                        Text(Money.format(-l.remainingCents)).monospacedDigit().sensitive(.amounts).fixedSize()
                    }
                    .appFont(.callout, weight: .medium)
                    HStack {
                        if let m = l.monthsLeft, m > 0, let end = Calendar.current.date(byAdding: .month, value: m, to: Date()) {
                            Text("Ende \(end.formatted(.dateTime.month(.wide).year()))")
                        }
                        Spacer()
                        Button("Durchspielen …") { plan(l) }.macLinkButton()
                    }
                    .appFont(.caption).foregroundStyle(Theme.secondary)
                }
            }
        }
    }
}

private struct AffordTile: View {
    let data: HomeData
    let balance: Int64
    @State private var amount: Double?
    @State private var day = Date()

    var body: some View {
        let today = AnalysisRange.iso(Date(), .current)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField("Betrag", value: $amount, format: .number.precision(.fractionLength(0...2)))
                    .textFieldStyle(.roundedBorder).frame(width: 100)
                Text("€")
                DatePicker("am", selection: $day, in: Date()..., displayedComponents: .date).labelsHidden()
            }
            .appFont(.callout)
            if let amount, amount > 0 {
                let cents = -Int64((amount * 100).rounded())
                let low = data.lowest(adding: cents, on: max(AnalysisRange.iso(day, .current), today), balance: balance, today: today)
                if let low {
                    Text(low.cents >= 0 ? String(localized: "Ja – der Kontostand bleibt im Plus.")
                                        : String(localized: "Knapp – das Konto rutscht ins Minus."))
                        .appFont(.callout, weight: .semibold)
                        .foregroundStyle(low.cents >= 0 ? Theme.inflow : Theme.warning)
                    Text("Tiefster Stand danach: \(Money.format(low.cents)) am \(DateText.medium(low.day))")
                        .appFont(.caption).foregroundStyle(Theme.secondary).sensitive(.amounts)
                }
            } else {
                Text("Betrag und Tag eingeben: die Prognose zeigt, ob das Geld reicht.")
                    .appFont(.caption).foregroundStyle(Theme.secondary)
            }
        }
    }
}

private struct YearReviewTile: View {
    let data: HomeData

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Dein Jahr \(String(data.lastYear)) in Zahlen").appFont(.callout, weight: .medium)
            AmountLine(String(localized: "Einnahmen"), data.lastYearIncome, tint: Theme.inflow)
            AmountLine(String(localized: "Ausgaben"), -data.lastYearSpent, tint: Theme.outflow)
            AmountLine(String(localized: "Gespart"), data.lastYearIncome - data.lastYearSpent, tint: Theme.outflow)
            if data.yearBeforeSpent > 0 {
                let change = Double(data.lastYearSpent - data.yearBeforeSpent) / Double(data.yearBeforeSpent) * 100
                Text("Ausgaben \(change >= 0 ? "+" : "")\(change, format: .number.precision(.fractionLength(0))) % zum Vorjahr")
                    .appFont(.caption).foregroundStyle(Theme.secondary).sensitive(.amounts)
            }
        }
    }
}
