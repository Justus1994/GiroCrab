import SwiftUI
import Charts
import GiroCrabCore

/// The start page „Übersicht“: tiles on a 12-column grid, each in one of the sizes its kind offers,
/// moved with the grip ⠿, sized from the menu or by dragging the corner (docs/STARTSEITE_UI.md).
struct HomeView: View {
    @Environment(AppModel.self) private var model
    @AppStorage(HomeLayoutStore.key) private var layoutRaw = ""
    @AppStorage(HomeLayoutStore.atLaunchKey) private var atLaunch = true
    @State private var data = HomeData()
    @State private var customizing = false
    @State private var loanPlanned: HomeData.Loan?
    @State private var dropTarget: String?

    static let rowHeight: CGFloat = 46
    static let spacing: CGFloat = 14

    private var tiles: [HomeTile] { HomeLayoutStore.decode(layoutRaw) }
    private func save(_ tiles: [HomeTile]) { layoutRaw = HomeLayoutStore.encode(tiles) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                GeometryReader { geo in
                    Color.clear.preference(key: HomeWidthKey.self, value: geo.size.width)
                }
                .frame(height: 0)
                HomeGridLayout(rowHeight: Self.rowHeight, spacing: Self.spacing) {
                    ForEach(tiles) { tile in
                        tileView(tile).homeSpan(tile.size)
                    }
                }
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

    @State private var width: CGFloat = 900

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Übersicht").appFont(.title2, weight: .semibold)
            Text(Date().formatted(date: .complete, time: .omitted)).appFont(.callout).foregroundStyle(Theme.secondary)
            Spacer()
            Button("Ansicht anpassen …", systemImage: "slider.horizontal.3") { customizing = true }
                .capturablePopover(isPresented: $customizing, arrowEdge: .bottom) { customizePopover }
        }
    }

    // MARK: - Customizing

    private var customizePopover: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Kacheln").appFont(.headline)
            ForEach(HomeTileKind.allCases) { kind in
                HStack {
                    Toggle(isOn: Binding(get: { tiles.contains { $0.kind == kind } },
                                         set: { on in
                                             var t = tiles
                                             if on { t.append(HomeTile(kind)) } else { t.removeAll { $0.kind == kind } }
                                             save(t)
                                         })) {
                        Label(kind.title, systemImage: kind.symbol)
                    }
                    .macCheckbox()
                    Spacer()
                    Button { save(tiles + [HomeTile(kind)]) } label: { Image(systemName: "plus") }
                        .buttonStyle(.borderless)
                        .help("Noch eine Kachel dieser Art")
                }
            }
            Divider()
            Toggle("Beim Start zeigen", isOn: $atLaunch).macCheckbox()
            Button("Standard wiederherstellen") { layoutRaw = "" }
            Text("Kacheln am Griff ⠿ verschieben, an der Ecke größer oder kleiner ziehen.")
                .appFont(.caption).foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(width: 300)
    }

    // MARK: - Tiles

    private func tileView(_ tile: HomeTile) -> some View {
        HomeTileFrame(
            tile: tile,
            unit: CGSize(width: (width - Self.spacing * 11) / 12 + Self.spacing, height: Self.rowHeight + Self.spacing),
            highlighted: dropTarget == tile.id,
            resize: { size in save(tiles.map { $0.id == tile.id ? HomeTile(copy: $0, size: size) : $0 }) },
            hide: { save(tiles.filter { $0.id != tile.id }) }
        ) {
            content(tile)
        }
        .dropDestination(for: String.self) { items, _ in
            guard let id = items.first?.replacingOccurrences(of: HomeLayoutStore.dragPrefix, with: ""),
                  items.first?.hasPrefix(HomeLayoutStore.dragPrefix) == true else { return false }
            save(HomeLayoutStore.move(id, to: tile.id, in: tiles))
            return true
        } isTargeted: { dropTarget = $0 ? tile.id : (dropTarget == tile.id ? nil : dropTarget) }
    }

    @ViewBuilder
    private func content(_ tile: HomeTile) -> some View {
        let size = tile.size
        let today = AnalysisRange.iso(Date(), .current)
        switch tile.kind {
        case .available:
            let week = data.dueWithin(days: 7, today: today).reduce(0) { $0 + $1.cents }
            BigNumber(cents: model.liquidBalance,
                      caption: String(localized: "auf Giro- und Tagesgeldkonten"),
                      detail: size == .small ? nil : String(localized: "nach den Zahlungen dieser Woche: \(Money.format(model.liquidBalance + week))"))
        case .month:
            VStack(alignment: .leading, spacing: 6) {
                BigNumber(cents: data.monthIncome - data.monthSpent, caption: String(localized: "Einnahmen minus Ausgaben"), signed: true)
                if size != .small {
                    AmountLine(String(localized: "Einnahmen"), data.monthIncome, tint: Theme.inflow)
                    AmountLine(String(localized: "Ausgaben"), -data.monthSpent, tint: Theme.outflow)
                }
            }
        case .lowest:
            LowestTile(points: data.forecast, large: size.rows >= 6 || size == .full, dailyCents: data.dailyCents)
        case .newBookings:
            NewBookingsTile(bookings: Array(data.newBookings.prefix(size.rows >= 6 ? 9 : 5)))
        case .cancellations:
            CancellationsTile(limit: size.rows >= 6 ? 8 : 4)
        case .dueThisWeek:
            DueList(items: Array(data.dueWithin(days: 7, today: today).prefix(size.rows >= 6 ? 9 : 5)))
        case .budgets:
            BudgetsTile(budgets: Array(data.budgets.sorted { $0.share > $1.share }.prefix(size.rows >= 6 ? 8 : 4)))
        case .hints:
            HintsTile(compact: size == .small)
        case .wealth:
            WealthTile(summary: WealthSummary(accounts: model.allAccounts))
        case .emergency:
            EmergencyTile(open: { model.showEmergencyFolder() })
        case .loan:
            LoansTile(loans: data.loans, plan: { loanPlanned = $0 })
        case .afford:
            AffordTile(data: data, balance: model.liquidBalance)
        case .yearReview:
            YearReviewTile(data: data)
        }
    }
}

private struct HomeWidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 900
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

extension HomeTile {
    init(copy: HomeTile, size: HomeTileSize) { self = copy; self.size = size }
}

extension AppModel {
    /// Changes whenever categories (and their budgets) are reloaded.
    var categoriesVersionKey: Int { categories.reduce(0) { $0 &+ Int($1.budgetCents ?? 0) &+ Int($1.id) } }
}

/// The frame every tile shares: grip ⠿ to move, title, ⋯ menu (sizes, hide) and the corner to size it.
private struct HomeTileFrame<Content: View>: View {
    let tile: HomeTile
    /// One grid column / row including the gap.
    let unit: CGSize
    let highlighted: Bool
    let resize: (HomeTileSize) -> Void
    let hide: () -> Void
    @ViewBuilder let content: Content
    @State private var dragging: CGSize?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.tertiary)
                    .frame(width: 16, height: 16)
                    .contentShape(Rectangle())
                    .draggable(HomeLayoutStore.dragPrefix + tile.id) {
                        Label(tile.kind.title, systemImage: tile.kind.symbol).padding(8)
                    }
                    .help("Ziehen, um die Kachel zu verschieben")
                Image(systemName: tile.kind.symbol).foregroundStyle(Theme.secondary).appFont(.caption)
                Text(tile.kind.title).appFont(.subheadline, weight: .semibold).lineLimit(1)
                Spacer(minLength: 0)
                Menu { menuItems } label: { Image(systemName: "ellipsis") }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .foregroundStyle(Theme.tertiary)
            }
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .clipped()
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(highlighted ? Theme.accent : Theme.border, lineWidth: highlighted ? 2 : 0.5))
        .overlay(alignment: .bottomTrailing) { corner }
        .overlay {
            if let dragging {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    .frame(width: dragging.width, height: dragging.height)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .allowsHitTesting(false)
            }
        }
        .contextMenu { menuItems }
    }

    @ViewBuilder private var menuItems: some View {
        Picker("Größe", selection: Binding(get: { tile.size }, set: resize)) {
            ForEach(tile.kind.sizes) { s in Text("\(s.title) (\(s.columns)×\(s.rows))").tag(s) }
        }
        Divider()
        Button("Ausblenden", systemImage: "eye.slash", action: hide)
    }

    private var corner: some View {
        Image(systemName: "arrow.up.left.and.arrow.down.right")
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(Theme.tertiary.opacity(0.7))
            .frame(width: 18, height: 18)
            .contentShape(Rectangle())
            .gesture(DragGesture(coordinateSpace: .global)
                .onChanged { v in
                    let w = CGFloat(tile.size.columns) * unit.width - HomeView.spacing + v.translation.width
                    let h = CGFloat(tile.size.rows) * unit.height - HomeView.spacing + v.translation.height
                    dragging = CGSize(width: max(w, 60), height: max(h, 40))
                }
                .onEnded { v in
                    dragging = nil
                    let cols = Double(tile.size.columns) + v.translation.width / unit.width
                    let rows = Double(tile.size.rows) + v.translation.height / unit.height
                    if let s = HomeTileSize.nearest(columns: cols, rows: rows, in: tile.kind.sizes), s != tile.size { resize(s) }
                })
            .help("Ziehen, um die Größe zu ändern")
            .padding(2)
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

/// „Kontostand und Prognose“: today's balance, the last weeks and the forecast (dashed, with its
/// band and the lowest day) – the same as the header chart, so both tell the same story.
private struct LowestTile: View {
    @Environment(AppModel.self) private var model
    let points: [ForecastData.Point]
    let large: Bool
    let dailyCents: Int64

    var body: some View {
        let low = ForecastData.lowest(points)
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(Money.format(model.liquidBalance)).appFont(.title2, weight: .semibold, monospacedDigit: true)
                    .foregroundStyle(Theme.outflow).sensitive(.amounts)
                Text("heute").appFont(.callout).foregroundStyle(Theme.secondary)
                Spacer(minLength: 0)
                if let low {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("tiefster Stand \(Money.format(low.cents))").appFont(.callout, weight: .medium, monospacedDigit: true)
                            .foregroundStyle(low.cents < 0 ? Theme.warning : Theme.secondary).sensitive(.amounts)
                        Text("erwartet am \(DateText.medium(low.day))").appFont(.caption).foregroundStyle(Theme.tertiary)
                    }
                }
            }
            if points.isEmpty {
                Text("Keine Prognose ohne Kontostand.").appFont(.callout).foregroundStyle(Theme.secondary)
            } else {
                // the last eight weeks, then the forecast in a third of the width
                BalanceChart(points: Array(model.history.suffix(56)), forecast: points,
                             showsBand: true, showsLowest: false, forecastShare: 0.4, followsList: false)
                    .sensitive(.amounts)
            }
            if large {
                Text("Feste Zahlungen plus Alltagsausgaben Ø \(Money.format(abs(dailyCents))) pro Tag (letzte 90 Tage)")
                    .appFont(.caption).foregroundStyle(Theme.tertiary).sensitive(.amounts)
            }
        }
    }
}

private struct NewBookingsTile: View {
    @Environment(AppModel.self) private var model
    let bookings: [Booking]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if bookings.isEmpty {
                Text("Alles gesehen.").appFont(.callout).foregroundStyle(Theme.secondary)
            }
            ForEach(bookings, id: \.id) { b in
                HStack(spacing: 8) {
                    Text(DateText.medium(b.bookingDate)).appFont(.caption, monospacedDigit: true).foregroundStyle(Theme.tertiary)
                        .fixedSize()
                    Text(b.merchantName.isEmpty ? b.counterparty : b.merchantName).lineLimit(1).sensitive()
                    Spacer(minLength: 4)
                    Menu {
                        CategoryMenuItems(nodes: model.categoryTree, parent: nil, current: b.categoryId,
                                          pick: { model.setCategory($0, for: b) },
                                          create: { model.newCategoryRequest = NewCategoryRequest(parent: $0, bookingIDs: [b.id]) })
                    } label: {
                        Text(b.categoryName.isEmpty ? String(localized: "Einordnen") : b.categoryName)
                            .lineLimit(1).sensitive(.labels)
                    }
                    .menuStyle(.borderlessButton).fixedSize()
                    .foregroundStyle(b.categoryName.isEmpty ? Theme.accent : Theme.secondary)
                    Text(Money.format(b.amountCents, currency: b.currency)).monospacedDigit()
                        .foregroundStyle(b.amountCents >= 0 ? Theme.inflow : Theme.outflow)
                        .sensitive(.amounts).fixedSize()
                }
                .appFont(.callout)
            }
            Spacer(minLength: 0)
            HStack {
                Button("Alle ansehen") { model.selectFromSidebar(.newBookings) }
                Spacer()
                Button("Alle als gelesen") { model.markAllChecked(accountIDs: model.allAccounts.map(\.id)) }
                    .disabled(model.newCount == 0)
            }
            .macLinkButton().appFont(.caption)
        }
    }
}

private struct CancellationsTile: View {
    @Environment(AppModel.self) private var model
    let limit: Int

    var body: some View {
        let items = model.subscriptionItems.compactMap { item -> (String, Date, Int)? in
            guard let s = SubscriptionContract.status(item.details), let d = s.deadline, let days = s.daysToDeadline,
                  days >= 0, !s.ended, !s.deadlinePassed else { return nil }
            return (item.name, d, days)
        }
        .sorted { $0.2 < $1.2 }
        VStack(alignment: .leading, spacing: 5) {
            if items.isEmpty {
                Text("Keine Kündigungsfrist in Sicht.").appFont(.callout).foregroundStyle(Theme.secondary)
                Text("Fristen trägst du unter „Abos & Verträge“ ein.").appFont(.caption).foregroundStyle(Theme.tertiary)
            }
            ForEach(items.prefix(limit), id: \.0) { name, date, days in
                HStack {
                    Text(name).lineLimit(1).sensitive()
                    Spacer()
                    Text(days == 0 ? String(localized: "heute") : String(localized: "in \(days) Tagen"))
                        .foregroundStyle(days <= 14 ? Theme.warning : Theme.secondary)
                    Text(date.formatted(date: .abbreviated, time: .omitted)).foregroundStyle(Theme.tertiary)
                }
                .appFont(.callout)
            }
            Spacer(minLength: 0)
            Button("Abos & Verträge") { model.selectFromSidebar(.subscriptions) }.macLinkButton().appFont(.caption)
        }
    }
}

private struct DueList: View {
    @Environment(AppModel.self) private var model
    let items: [HomeData.Due]

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if items.isEmpty { Text("Diese Woche ist nichts fällig.").appFont(.callout).foregroundStyle(Theme.secondary) }
            ForEach(items) { d in
                HStack {
                    Text(DateText.medium(d.day)).monospacedDigit().foregroundStyle(Theme.tertiary).fixedSize()
                    Text(d.name).lineLimit(1).sensitive()
                    Spacer()
                    Text(Money.format(d.cents)).monospacedDigit().foregroundStyle(d.cents >= 0 ? Theme.inflow : Theme.outflow)
                        .sensitive(.amounts).fixedSize()
                }
                .appFont(.callout)
            }
            Spacer(minLength: 0)
            Button("Geplant") { model.selectFromSidebar(.planned) }.macLinkButton().appFont(.caption)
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
                    ProgressView(value: min(b.share, 1))
                        .tint(b.share > 1 ? Theme.warning : Theme.accent)
                }
            }
        }
    }
}

private struct HintsTile: View {
    @Environment(AppModel.self) private var model
    let compact: Bool

    var body: some View {
        let uncategorized = model.allAccounts.reduce(0) { $0 + Int($1.uncategorizedCount) }
        let lines: [(String, SidebarItem)] = [
            uncategorized > 0 ? (String(localized: "\(uncategorized) Buchungen ohne Kategorie"), .uncategorized) : nil,
            model.plannedCount > 0 ? (String(localized: "\(model.plannedCount) geplante Zahlungen"), .planned) : nil,
        ].compactMap { $0 }
        VStack(alignment: .leading, spacing: 4) {
            if lines.isEmpty { Text("Alles erledigt.").appFont(.callout).foregroundStyle(Theme.secondary) }
            ForEach(lines.prefix(compact ? 2 : 5), id: \.0) { text, target in
                Button { model.selectFromSidebar(target) } label: {
                    Label(text, systemImage: "circle.fill").labelStyle(HintLabelStyle())
                }
                .buttonStyle(.plain)
                .appFont(.callout)
            }
        }
    }
}

private struct HintLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.font(.system(size: 5)).foregroundStyle(Theme.accent)
            configuration.title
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
            Spacer(minLength: 0)
            Button("Vermögen") { model.selectFromSidebar(.wealth) }.macLinkButton().appFont(.caption)
        }
    }
}

private struct EmergencyTile: View {
    @AppStorage(EmergencyFolder.updatedKey) private var updated = ""
    let open: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(EmergencyFolder.updatedText(updated)).appFont(.callout)
                .foregroundStyle(EmergencyFolder.isDue(updated) ? Theme.warning : Theme.secondary)
            Button("Öffnen …", action: open).macLinkButton().appFont(.caption)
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
