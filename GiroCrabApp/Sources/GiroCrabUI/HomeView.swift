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

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                TileBoard(raw: $layoutRaw, standard: HomeLayoutStore.standard,
                          title: { $0 == .month ? Date().formatted(.dateTime.month(.wide)) : $0.title }, link: link) { content($0) }
            }
            .padding(20)
        }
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

    private var customizePopover: some View {
        BoardCustomizer(raw: $layoutRaw, standard: HomeLayoutStore.standard, done: { customizing = false }) {
            #if os(iOS)
            // the Mac has it in Einstellungen › Allgemein
            Toggle(isOn: $atLaunch) { Text("Beim Start zeigen").frame(maxWidth: .infinity, alignment: .leading) }
                .toggleStyle(.switch)
                .frame(minHeight: 32)
            #endif
        }
    }

    private func link(_ kind: HomeTileKind) -> HomeTileLink? {
        switch kind {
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

extension AppModel {
    /// Changes whenever categories (and their budgets) are reloaded.
    var categoriesVersionKey: Int { categories.reduce(0) { $0 &+ Int($1.budgetCents ?? 0) &+ Int($1.id) } }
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
