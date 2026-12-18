import SwiftUI
import Charts
import GiroCrabCore

/// Right-click / long-press menu on the header's account info: copies bank details,
/// IBAN or balance as plain text.
struct AccountCopyMenu: View {
    let account: Account

    var body: some View {
        // From the Bundesbank BLZ list (German IBANs only); looked up once per menu.
        let bic = bicForIban(iban: account.iban)
        Section("In Zwischenablage kopieren") {
            if !account.iban.isEmpty {
                Button("Bankverbindung") { copyToPasteboard(bankDetails(bic: bic)) }
                Button("IBAN") { copyToPasteboard(account.iban) }
            }
            if let bic {
                Button("BIC") { copyToPasteboard(bic) }
            }
            Button("Kontostand") { copyToPasteboard(Money.clipboard(account.balanceCents)) }
        }
    }

    func bankDetails(bic: String?) -> String {
        let bank: String
        switch (bic, account.bankName.isEmpty) {
        case (let b?, false): bank = "BIC: \(b) (\(account.bankName))"
        case (let b?, true): bank = "BIC: \(b)"
        case (nil, false): bank = "Bank: \(account.bankName)"
        case (nil, true): bank = ""
        }
        return [
            account.owner.isEmpty ? "" : "Name: \(account.owner)",
            "IBAN: \(formatIBAN(account.iban))",
            bank,
        ].filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

/// Header card of the stream: title, balance, calm balance chart and the
/// monthly KPIs (consumption is always shown without ETF plans / perks).
/// The chart follows „Diagramm anzeigen“, the KPIs follow „Auswertungen anzeigen“;
/// folding the chart keeps its controls (GitHub #1760).
/// The account holder shown under the bank/IBAN line; nil when empty (#606).
func accountHolderLine(_ a: Account) -> String? {
    let owner = a.owner.trimmingCharacters(in: .whitespacesAndNewlines)
    return owner.isEmpty ? nil : owner
}

/// One line for the folded account header: "bank · IBAN" and the account's own note, whose line
/// breaks become spaces (GitHub #1621). Shared by the cash header and the holdings header.
enum CompactAccountLine {
    static func text(subtitle: String, note: String) -> String {
        let flat = note.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }.joined(separator: " ")
        return [subtitle, flat].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

#if os(macOS)
enum BookingHeaderCopyAccess {
    static func accountForMenu(_ account: Account?, unlocked: Bool, redaction: ReportRedaction) -> Account? {
        // The menu can copy bank details and balances.
        guard unlocked, redaction.allowsWholeBookingCopy else { return nil }
        return account
    }
}
#endif

struct CardAvailability: Equatable {
    let available: Int64
    let limit: Int64?
    let isEstimated: Bool

    init?(available: Int64?, limit: Int64?, balance: Int64) {
        self.limit = limit
        if let available {
            self.available = available
            self.isEstimated = false
        } else if let limit {
            self.available = max(0, limit + balance)
            self.isEstimated = true
        } else {
            return nil
        }
    }
}

struct StreamHeaderCard: View {
    /// macOS draws the card in two parts: the figures lie on the header band, the filter row below it.
    enum Part { case all, figures, filters }
    var part = Part.all
    @Environment(AppModel.self) private var model
    @Environment(\.textScale) private var textScale
    @Environment(\.reportRedaction) private var redaction
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .caption2) private var accessibleBalanceChartHeight: CGFloat = 66
    #endif
    #if os(macOS)
    @State private var hoveredHeaderButton: HeaderHoverHint?
    #endif
    @State private var showDocuments = false
    /// Where the tag button sits in the filter row: the tag popover points at it (#228).
    @State private var tagButtonFrame: CGRect = .zero
    @State private var showAmountFilter = false
    @AppStorage(ViewLayout.statisticsKey) private var showStatistics: Bool = true
    @AppStorage(ViewLayout.compactHeaderKey) private var compactHeader: Bool = false
    @AppStorage(ViewLayout.lastFetchKey) private var showLastFetch: Bool = false
    #if os(macOS)
    @AppStorage(ViewLayout.headerBankNameKey) private var showBankName = true
    @AppStorage(ViewLayout.headerAccountIdentifierKey) private var showAccountIdentifier = true
    @AppStorage(ViewLayout.headerAccountHolderKey) private var showAccountHolder = true
    @AppStorage(ViewLayout.headerAccountNoteKey) private var showAccountNote = true
    @AppStorage(ViewLayout.headerCardAvailabilityKey) private var showCardAvailability = true
    @AppStorage(ViewLayout.headerCardAvailabilityPlacementKey) private var cardPlacement = CardAvailabilityPlacement.trailing
    #endif
    @AppStorage(BalanceChartStyle.defaultsKey) private var chartStyle: BalanceChartStyle = .line
    /// Height of the chart in the header, changed with the grip under it.
    @AppStorage("headerChart.height") private var headerChartHeight = 56.0
    /// The forecast in the header chart (dashed, next 60 days); switched in the chart's menu.
    @AppStorage(ForecastData.headerKey) private var showForecast = true
    @State private var forecastPoints: [ForecastData.Point] = []
    @AppStorage(ForecastData.horizonKey) private var forecastDays = ForecastData.horizon
    @AppStorage(ForecastData.bandKey) private var showBand = true
    @AppStorage(ForecastData.lowestKey) private var showLowest = true
    @AppStorage(ForecastData.shareKey) private var forecastShare = 0.0
    @State private var headerChartLive: Double?
    #if os(macOS)
    @State private var pendingCents: Int64 = 0
    #endif
    @Environment(\.textScale) private var headerTextScale
    @AppStorage(ViewLayout.headerChartCollapsedKey) private var chartCollapsed: Bool = false
    @AppStorage(BalanceBarUnit.defaultsKey) private var barUnit: BalanceBarUnit = .automatic

    private var account: Account? {
        if case .account(let id) = model.shownSelection { return model.account(for: id) }
        return nil
    }

    private func accountIdentifier(_ account: Account) -> String {
        if !account.iban.isEmpty { return formatIBAN(account.iban) }
        #if os(macOS)
        return account.accountNumber
        #else
        return ""
        #endif
    }

    /// "Offline note · bank · IBAN or account number" under the account name.
    private func accountSubtitle(_ a: Account) -> String {
        ([model.isOffline(a.id) ? OfflineAccountOptions.subtitle(a) : ""] + [a.bankName, accountIdentifier(a)])
            .filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// The folded title row: the subtitle plus the account's own note on one line (#1621).
    private func compactAccountLine(_ a: Account) -> String {
        CompactAccountLine.text(subtitle: accountSubtitle(a), note: model.accountNote(for: a.id))
    }

    #if os(macOS)
    private enum AccountDetail: Hashable {
        case bank, identifier, holder, fetch, offline, note
    }

    private func accountIdentityLine(_ account: Account) -> some View {
        let fetch = showLastFetch && !redaction.contains(.personal)
            ? model.lastFetchText(for: account, absolute: true) : nil
        let details: [(id: AccountDetail, text: String)] = [
            (.bank, showBankName ? account.bankName : ""),
            (.identifier, showAccountIdentifier ? accountIdentifier(account) : ""),
            (.holder, compactHeader && showAccountHolder ? accountHolderLine(account) ?? "" : ""),
            (.fetch, fetch?.text ?? ""),
            (.offline, model.isOffline(account.id) ? OfflineAccountOptions.subtitle(account) : ""),
            (.note, compactHeader && showAccountNote
                ? CompactAccountLine.text(subtitle: "", note: model.accountNote(for: account.id)) : ""),
        ].filter { !$0.text.isEmpty }

        return BookingHeaderDetailsLayout(spacing: 8) {
            ForEach(details, id: \.id) { detail in
                HStack(spacing: 8) {
                    if detail.id != details.first?.id { accountInfoDivider }
                    switch detail.id {
                    case .bank, .identifier:
                        accountCopyTarget(account) { accountInfoText(detail.text) }
                    case .fetch:
                        Label {
                            Text(detail.text)
                        } icon: {
                            Image(systemName: "clock")
                        }
                        .appFont(.caption, monospacedDigit: true)
                        .accessibilityLabel("Letzter Abruf")
                        .accessibilityValue(Text(detail.text))
                        .help(fetch?.help ?? String(localized: "Noch nie abgerufen"))
                    case .holder, .offline, .note:
                        accountInfoText(detail.text)
                    }
                }
            }
        }
        .appFont(.caption)
        .foregroundStyle(BandText.secondary)
        .lineLimit(1)
        .clipped()
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func accountCopyTarget<Content: View>(_ account: Account?, @ViewBuilder content: () -> Content) -> some View {
        if let account = BookingHeaderCopyAccess.accountForMenu(account, unlocked: model.isUnlocked, redaction: redaction) {
            content().contextMenu { AccountCopyMenu(account: account) }
        } else {
            content()
        }
    }

    private var accountInfoDivider: some View {
        Divider().frame(height: 12 * textScale).accessibilityHidden(true)
    }

    private var headerSeparator: some View {
        Divider().frame(height: 20 * textScale).accessibilityHidden(true)
    }
    #endif

    private func accountInfoText(_ text: String) -> some View {
        Text(text)
            .sensitive()
            .appFont(.caption)
            .foregroundStyle(BandText.secondary)
            .lineLimit(1)
            .help(redaction.masking(text))
    }

    @ViewBuilder
    private var accountTitle: some View {
        let title = Text(model.title)
            .sensitive(account == nil ? .labels : .personal)
            .appFont(compactHeader ? .subheadline : .title2, weight: .semibold)
            .foregroundStyle(Theme.text)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .contentShape(Rectangle())
        #if os(macOS)
        accountCopyTarget(account) { title }
        #else
        title
        #endif
    }

    private func accountHolder(_ account: Account) -> some View {
        // Keep the row height when the account has no holder (#2612).
        let holder = accountHolderLine(account)
        return Text(holderLineText(holder))
            .sensitive()
            .appFont(.caption)
            .foregroundStyle(BandText.secondary)
            .lineLimit(1)
            .help(holder.map { redaction.masking($0) } ?? "")
            .opacity(holder == nil ? 0 : 1)
            .accessibilityHidden(holder == nil)
    }

    @ViewBuilder
    private func accountNote(_ account: Account) -> some View {
        let note = model.accountNote(for: account.id)
        if !note.isEmpty {
            Text(note)
                .sensitive()
                .appFont(.caption)
                .foregroundStyle(BandText.secondary)
                .lineLimit(2)
                .help(redaction.masking(note))
        }
    }

    private var compactHeaderTitle: LocalizedStringKey {
        compactHeader ? "Kopfbereich einblenden" : "Kopfbereich minimieren"
    }

    /// Chart and its controls follow only the chart fold; the KPI row follows
    /// „Auswertungen anzeigen“ (GitHub #1760).
    private var analysis: (chart: Bool, controls: Bool, kpis: Bool) {
        ViewLayout.headerAnalysis(statistics: showStatistics, chartCollapsed: chartCollapsed, compact: compactHeader)
    }

    /// „Alle Konten“ (#2560): what „Verfügbar“ counts (tooltip of its amount and label); empty elsewhere.
    /// Points to the total below only while that row is shown.
    private var availableHelp: String {
        switch model.shownSelection {
        case .allAccounts, .none:
            let counted = String(localized: "„Verfügbar“ zählt Giro-, Tagesgeld-, Karten-, Zahlungsdienst- und Bargeldkonten sowie eingerechnete Bestellkonten – ohne Festgeld, Bausparen, Depots und Kredite.")
            guard !compactHeader, model.headerOverallTotal != nil else { return counted }
            return counted + " " + String(localized: "Die Summe aller Konten steht darunter.")
        default: return ""
        }
    }

    @ViewBuilder
    private func cardAvailabilityLine(stacked: Bool, markEstimate: Bool) -> some View {
        if let a = account, let credit = CardAvailability(
            available: a.availableCreditCents, limit: a.creditLimitCents, balance: a.balanceCents
        ) {
            let available = Money.format(credit.available, currency: a.currency)
            Group {
                if let limit = credit.limit {
                    let total = Money.format(limit, currency: a.currency)
                    if credit.isEstimated && markEstimate {
                        Text("Verfügbar \(available) von \(total) (berechnet)")
                    } else {
                        Text("Verfügbar \(available) von \(total)")
                    }
                } else {
                    Text("Verfügbar \(available)")
                }
            }
            .sensitive(.amounts)
            .appFont(.caption, monospacedDigit: true)
            .foregroundStyle(BandText.secondary)
            .lineLimit(stacked ? nil : 1)
            .fixedSize(horizontal: false, vertical: stacked)
        }
    }

    #if os(macOS)
    @ViewBuilder
    private func cardAvailability(at position: CardAvailabilityPlacement) -> some View {
        if showCardAvailability && cardPlacement == position {
            cardAvailabilityLine(stacked: false, markEstimate: true)
                .minimumScaleFactor(0.75)
        }
    }
    #endif

    private func balanceSummary(_ hb: (label: String, cents: Int64), stacked: Bool) -> some View {
        VStack(alignment: stacked ? .leading : .trailing, spacing: 2) {
            Text(Money.format(hb.cents, currency: model.balanceCurrency))
                .sensitive(.amounts)
                .appFont(compactHeader ? .subheadline : .largeTitle, weight: .semibold, monospacedDigit: true)
                .foregroundStyle(account?.kind == .loan ? Theme.loan : Theme.text)
                .lineLimit(stacked ? nil : 1)
                .minimumScaleFactor(stacked ? 1 : 0.6)
                .fixedSize(horizontal: false, vertical: stacked)
                .help(availableHelp)
            if !compactHeader {
                Text(hb.label).appFont(.caption).foregroundStyle(BandText.secondary)
                    .help(availableHelp)
                #if os(macOS)
                if pendingCents != 0 {
                    Text("nach Vorgemerktem \(Money.format(hb.cents + pendingCents, currency: model.balanceCurrency))")
                        .sensitive(.amounts)
                        .appFont(.caption, monospacedDigit: true).foregroundStyle(BandText.secondary)
                        .lineLimit(1).fixedSize()
                        .help("Der Kontostand, sobald die vorgemerkten Buchungen gebucht sind.")
                }
                #endif
                // „Alle Konten“: the sidebar's total beside „Verfügbar“ (#2560)
                if let overall = model.headerOverallTotal {
                    OverallTotalLine(cents: overall, currency: model.balanceCurrency, stacked: stacked)
                }
                #if os(iOS)
                cardAvailabilityLine(stacked: stacked, markEstimate: false)
                if showLastFetch, let a = account, let fetch = model.lastFetchText(for: a) {
                    Text(fetch.text)
                        .sensitive()
                        .appFont(.caption)
                        .foregroundStyle(BandText.secondary)
                        .lineLimit(1)
                        .help(fetch.help ?? "")
                }
                #endif
            }
            #if os(macOS)
            cardAvailability(at: .belowBalance)
            #endif
            if case .category = model.shownSelection, !model.categoryOtherCurrencies.isEmpty {
                Text("Zusätzlich: \(model.categoryOtherCurrencies.map { Money.format($0.cents, currency: $0.currency) }.joined(separator: " · "))")
                    .sensitive(.amounts)
                    .appFont(.caption, monospacedDigit: true)
                    .foregroundStyle(BandText.secondary)
                    .lineLimit(stacked ? nil : 1)
                    .fixedSize(horizontal: false, vertical: stacked)
                    .help("Weitere Währungen werden nicht umgerechnet und nicht in die Summe einbezogen.")
            }
            if account == nil, let split = model.headerTotalSplit {
                Text("Zusätzlich: \(split.others.map { Money.format($0.cents, currency: $0.currency) }.joined(separator: " · "))")
                    .sensitive(.amounts)
                    .appFont(.caption, monospacedDigit: true)
                    .foregroundStyle(BandText.secondary)
                    .lineLimit(stacked ? nil : 1)
                    .fixedSize(horizontal: false, vertical: stacked)
                    .help("Weitere Währungen werden nicht umgerechnet und nicht in die Summe einbezogen.")
            } else if model.isOrderSelection, !model.orderSelectionExtraCurrencies.isEmpty {
                // Order evidence in further currencies is listed without summing it (#337).
                Text("Zusätzlich: \(model.orderSelectionExtraCurrencies.map { Money.format($0.cents, currency: $0.currency) }.joined(separator: " · "))")
                    .sensitive()
                    .appFont(.caption, monospacedDigit: true)
                    .foregroundStyle(BandText.secondary)
                    .lineLimit(stacked ? nil : 1)
                    .fixedSize(horizontal: false, vertical: stacked)
                    .help("Weitere Währungen werden nicht umgerechnet und nicht in die Summe einbezogen.")
            }
        }
        .contextMenu {
            Button("\(hb.label) kopieren", systemImage: "doc.on.doc") { copyToPasteboard(Money.clipboard(hb.cents)) }
        }
    }

    var body: some View {
        if part == .filters {
            // an area of its own: a soft accent tint, whatever colour the band above has
            filterRow.flatSection(vertical: 8).background(Theme.card)
        } else {
            figures
        }
    }

    @ViewBuilder
    private var figures: some View {
        @Bindable var model = model
        let balance = model.headerBalance
        #if os(iOS)
        let stackBalance = sizeClass == .compact && dynamicTypeSize.isAccessibilitySize
            && (model.shownSelection == .allAccounts || account != nil)
        #else
        let stackBalance = false
        #endif
        VStack(alignment: .leading, spacing: ViewLayout.sectionSpacing) {
            HStack(alignment: compactHeader ? .center : .top) {
                // Minimise the header: more room for the booking list (GitHub #358).
                CardChevron(collapsed: $compactHeader, customTitle: compactHeaderTitle)
                VStack(alignment: .leading, spacing: 3) {
                    if compactHeader, let a = account {
                        // Folded: name and bank · IBAN side by side; the filters sit in the row
                        // below, once (GitHub #1621).
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            accountTitle.layoutPriority(1)
                            #if os(macOS)
                            accountIdentityLine(a)
                            #else
                            accountInfoText(compactAccountLine(a))
                            #endif
                        }
                    } else {
                        accountTitle
                    }
                    if !compactHeader {
                    Group {
                        if let a = account {
                            #if os(macOS)
                            accountIdentityLine(a)
                            #else
                            Text(accountSubtitle(a)).sensitive()
                            #endif
                            #if os(macOS)
                            if showAccountHolder { accountHolder(a) }
                            if showAccountNote { accountNote(a) }
                            #else
                            accountHolder(a)
                            accountNote(a)
                            #endif
                        } else {
                            // Mac: the sidebar's bottom bar says it, once is enough
                            #if !os(macOS)
                            Text(model.lastSyncText)
                            #endif
                        }
                    }
                    .appFont(.caption)
                    .foregroundStyle(BandText.secondary)
                    }
                    #if os(macOS)
                    if !model.isOrderSelection, analysis.kpis { kpiLine }
                    #endif
                }
                #if os(iOS)
                .contextMenu {
                    if let a = account { AccountCopyMenu(account: a) }
                }
                #endif
                #if os(iOS)
                // long-press is invisible on iPhone/iPad: show an explicit entry too
                if let a = account {
                    Menu { AccountCopyMenu(account: a) } label: {
                        Image(systemName: "doc.on.doc").appFont(.caption).foregroundStyle(BandText.secondary)
                    }
                    .accessibilityLabel("In Zwischenablage kopieren")
                }
                #endif
                Spacer()
                #if os(macOS)
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    cardAvailability(at: .trailing)
                    if let balance { balanceSummary(balance, stacked: false).layoutPriority(1) }
                }
                #else
                if !stackBalance, let balance {
                    balanceSummary(balance, stacked: false)
                }
                #endif
            }

            if stackBalance, let balance {
                balanceSummary(balance, stacked: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if !compactHeader, let a = account, a.kind == .loan {
                LoanProgressCard(account: a, compact: true)
            }

            if model.isOrderSelection {
                // pure order selection (single account, group of order accounts):
                // evidence tiles instead of chart and money KPIs (#337); like the
                // money KPIs they follow „Auswertungen anzeigen“ (#1760)
                if analysis.kpis {
                    OrderAccountKPIView(summary: model.orderAccountSummary, currency: model.orderSelectionCurrency ?? account?.currency ?? "EUR", period: model.periodSubtitle)
                }
            } else if analysis.controls && model.scope != .investments {
                VStack(alignment: .leading, spacing: 4) {
                    if analysis.chart {
                        if wide {
                            // Mac and iPad: drag the grip under the header to look closer (docs/AUSWERTUNG_UI.md)
                            headerChart
                                .chartTextScale(height: headerChartLive ?? headerChartHeight, standard: 56, base: headerTextScale)
                                .frame(height: headerChartLive ?? headerChartHeight)
                        } else {
                            // iPhone: 44 pt = HIG minimum hit region (the chart is tappable)
                            headerChart.frame(height: 44)
                        }
                    }
                    // below the chart, also while it is hidden (#634): its type, bar width and what it shows,
                    // all in one row (macOS too; the toolbar keeps only list / table)
                    #if os(macOS)
                    HStack {
                        if showsForecastHere, !chartCollapsed, chartStyle == .line, let low = ForecastData.lowest(forecastPoints) {
                            Text("Tiefster Stand \(Money.format(low.cents, currency: model.balanceCurrency)), erwartet am \(DateText.medium(low.day))")
                                .appFont(.caption, monospacedDigit: true)
                                .foregroundStyle(low.cents < 0 ? AnyShapeStyle(Theme.warning) : AnyShapeStyle(BandText.secondary)).sensitive(.amounts)
                        }
                        Spacer()
                        HeaderViewButton(collapsed: $chartCollapsed, offersForecast: model.selectionHasBalances)
                    }
                    #else
                    HeaderChartControls(collapsed: $chartCollapsed) {
                        chartUnitMenu
                        if wide && !chartCollapsed && model.selectionHasBalances && chartStyle == .line {
                            Divider().frame(height: 14)
                            ChartShowOptions()
                        }
                    }
                    #endif
                }
            }

            #if !os(macOS)
            if analysis.kpis, !model.isOrderSelection {
            if wide {
                HStack(spacing: 0) { kpis }
                    .frame(maxWidth: .infinity)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                // iPhone: the same three figures in one line
                HStack(spacing: 10) {
                    Text("Ausgaben \(kpiValue(-model.consumptionThisMonth))").foregroundStyle(Theme.outflow).sensitive(.amounts)
                    Text("Einnahmen \(kpiValue(model.incomeThisMonth))").foregroundStyle(Theme.inflow).sensitive(.amounts)
                    Text("Übrig \(kpiValue(model.incomeThisMonth - model.consumptionThisMonth))").foregroundStyle(Theme.secondary).sensitive(.amounts)
                    Spacer(minLength: 0)
                }
                .appFont(.caption, weight: .medium, monospacedDigit: true)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            }
            }
            #endif

            if part == .all {
                filterRow
            }
            // the grip sits at the lower edge of the header, between it and the tiles below
            // (it sizes the chart above); not between the chart and its figures
            if wide && analysis.controls && model.scope != .investments && analysis.chart {
                ChartResizeGrip(stored: $headerChartHeight, live: $headerChartLive, range: 56...480, standard: 56)
            }
        }
        .flatSection(vertical: compactHeader ? 5 : ViewLayout.sectionPadding)
        #if os(macOS)
        .task(id: "\(model.headerBalanceAccounts)#\(model.totalsVersion)") {
            let sum = await model.pendingSum(accounts: model.headerBalanceAccounts)
            if !Task.isCancelled { pendingCents = sum }
        }
        #endif
    }

    /// The forecast in the header chart: Mac only for now (the iPhone/iPad chart is 44 pt high and
    /// has no row below it to switch the forecast off).
    private var showsForecastHere: Bool { wide && showForecast && model.selectionHasBalances }

    /// Mac and iPad: the full header (three figures, a sizable chart with its options);
    /// iPhone: the compact one.
    private var wide: Bool {
        #if os(macOS)
        true
        #else
        sizeClass != .compact
        #endif
    }

    /// Mac: the forecast is one dashed line with its lowest day, no band.
    private static var showsForecastBand: Bool {
        #if os(macOS)
        false
        #else
        true
        #endif
    }

    private var forecastKey: String {
        "\(showForecast)#\(forecastDays)#\(model.selectionHasBalances)#\(model.currentFilter.accountIds)#\(model.headerBalance?.cents ?? 0)#\(model.totalsVersion)"
    }

    private func loadForecast() async {
        guard showForecast, model.selectionHasBalances, let balance = model.headerBalance?.cents else { forecastPoints = []; return }
        let result = await model.loadForecast(balance: balance, accounts: model.currentFilter.accountIds, days: forecastDays)
        guard !Task.isCancelled else { return }
        forecastPoints = result.points
        ForecastToggle.lastDaily = result.dailyCents
    }

    private var isCategory: Bool {
        if case .category = model.shownSelection { return true }
        return false
    }

    private var usesLargerBalanceAxes: Bool {
        #if os(iOS)
        dynamicTypeSize.isAccessibilitySize && chartStyle != .pie && !isCategory
        #else
        false
        #endif
    }

    /// Bar width next to the chart type: category sums (line or bars), balance bars.
    @ViewBuilder
    private var chartUnitMenu: some View {
        if chartStyle != .pie {
            if isCategory {
                BarUnitMenu(selection: Binding(get: { model.effectiveCategoryBarUnit },
                                               set: { model.categoryBarUnit = $0; model.reloadCategoryHistory() }),
                            units: BalanceBarUnit.categoryCases)
            } else if chartStyle == .bars {
                BarUnitMenu(selection: $barUnit, units: BalanceBarUnit.balanceCases,
                            resolved: barUnit == .automatic ? barUnit.resolved(dayCount: model.history.count) : nil)
            }
        }
    }

    /// Chart of the header in the chosen type (#634); a category's sums, else the balance history.
    @ViewBuilder
    private var headerChart: some View {
        if chartStyle == .pie {
            Group {
                if case .category(let id) = model.shownSelection {
                    HeaderPieChart(
                        slices: HeaderPieSlices.fold(HeaderPieSlices.subcategories(of: id, in: model.categories), limit: HeaderPieSlices.limit),
                        emptyText: "Keine Buchungen im Zeitraum"
                    ) { slice in
                        if let sub = Int64(slice) { model.sidebarSelection = .category(sub) }
                    }
                } else {
                    AccountExpensePie()
                }
            }
            .contextMenu { ChartStyleInlinePicker() }
        } else if case .category = model.shownSelection {
            // a category's sums per month read as bars: a line between a few month totals only slopes
            CategorySumChart(sums: model.categoryHistory, style: chartStyle == .line ? .bars : chartStyle)
        } else {
            BalanceChart(points: model.history, forecast: showsForecastHere ? forecastPoints : [],
                         offersForecast: model.selectionHasBalances, showsBand: Self.showsForecastBand && showBand, showsLowest: Self.showsForecastBand ? showLowest : true,
                         forecastShare: forecastShare, onForecastShare: { forecastShare = $0 },
                         currency: model.historyCurrency) { model.jumpToDay($0) }
                .task(id: forecastKey) { await loadForecast() }
        }
    }

    /// The tiles belong to the selection: no stale sums while it loads or after its load failed.
    private func kpiValue(_ cents: Int64) -> String {
        model.selectionFiguresMissing ? "–" : Money.format(cents, currency: model.balanceCurrency)
    }

    /// "Zusätzlich" line of a tile: its value in the currencies other than EUR (#1049); none while loading.
    private func kpiExtra(_ pick: (CurrencyFlow) -> Int64) -> String? {
        model.selectionFiguresMissing ? nil : model.otherCurrencyText(pick)
    }

    #if os(macOS)
    /// The three figures in one line under the title; the period is named in the filter row.
    private var kpiLine: some View {
        let left = model.incomeThisMonth - model.consumptionThisMonth
        return HStack(alignment: .firstTextBaseline, spacing: 24) {
            figure("Ausgaben", -model.consumptionThisMonth, Theme.outflow, extra: kpiExtra { -$0.consumptionCents })
                .help("Ausgaben ohne Sparpläne und Umbuchungen")
            figure("Einnahmen", model.incomeThisMonth, Theme.inflow, extra: kpiExtra { $0.incomeCents })
            Button { model.showRecurringSheet = true } label: {
                figure("Übrig", left, left >= 0 ? Theme.inflow : Theme.outflow)
            }
            .buttonStyle(.plain)
            .help(redaction.masking(leftDetail, .amounts))
        }
        .padding(.top, 3)
    }

    private func figure(_ title: LocalizedStringKey, _ cents: Int64, _ tint: Color, extra: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(title).appFont(.callout).foregroundStyle(BandText.secondary)
                Text(kpiValue(cents)).appFont(.body, weight: .semibold, monospacedDigit: true).foregroundStyle(tint).sensitive(.amounts)
            }
            if let extra {
                Text("Zusätzlich: \(extra)").appFont(.caption2, monospacedDigit: true).foregroundStyle(BandText.secondary).sensitive(.amounts)
            }
        }
        .lineLimit(1)
        .fixedSize()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
    #endif

    /// Three figures (Ausgaben, Einnahmen, Übrig): what was spent, what came in, what is left.
    /// Invested money and the fixed costs still due are details of „Übrig“ (its line and its click).
    @ViewBuilder
    private var kpis: some View {
        let missing = model.selectionFiguresMissing
        let left = model.incomeThisMonth - model.consumptionThisMonth
        KPI(title: "Ausgaben", subtitle: LocalizedStringKey(model.periodSubtitle), value: kpiValue(-model.consumptionThisMonth), tint: Theme.outflow,
            extra: kpiExtra { -$0.consumptionCents })
            .help("Ausgaben ohne Sparpläne und Umbuchungen")
        kpiDivider
        KPI(title: "Einnahmen", subtitle: LocalizedStringKey(model.periodSubtitle), value: kpiValue(model.incomeThisMonth), tint: Theme.inflow,
            extra: kpiExtra { $0.incomeCents })
        kpiDivider
        Button { model.showRecurringSheet = true } label: {
            KPI(title: "Übrig", subtitle: missing ? "–" : LocalizedStringKey(leftDetail),
                value: kpiValue(left), tint: left >= 0 ? Theme.inflow : Theme.outflow, disclosure: true)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .help("Einnahmen minus Ausgaben. Klick: wiederkehrende Zahlungen")
    }

    /// „davon 1.250 € angelegt · Fixkosten offen 289 €“: the two figures that used to be tiles of their own.
    private var leftDetail: String {
        var parts: [String] = []
        if model.investedThisMonth != 0 {
            parts.append(String(localized: "\(Money.format(model.investedThisMonth, currency: model.balanceCurrency)) angelegt"))
        }
        let open = model.recurringMonth?.openExpenseCents ?? 0
        if open != 0 {
            parts.append(String(localized: "Fixkosten offen \(Money.format(-open, currency: model.balanceCurrency))"))
        }
        return parts.isEmpty ? model.periodSubtitle : parts.joined(separator: " · ")
    }

    /// Hairline between the flat KPI columns (instead of a bordered tile each).
    private var kpiDivider: some View {
        Divider()
            .frame(height: 30)
            .padding(.vertical, 4)
    }

    @ViewBuilder
    private var filterRow: some View {
        @Bindable var model = model
        // Never let the fixed-size filter controls widen the header card: they scroll when the
        // row is too narrow, the count stays at its end. Always the scroll view, no `ViewThatFits`:
        // the split view measures the column at width 0 on every frame of a sidebar animation or
        // window resize, and `ViewThatFits` then built a scrolling copy of the controls (menus,
        // pop-up buttons) and dropped it again in the layout right after (#1131).
        HStack(spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                filterControls.fixedSize(horizontal: true, vertical: false)
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            #if os(macOS)
            .coordinateSpace(.named(HeaderHoverHint.space))
            .overlay(alignment: .topLeading) {
                if let hoveredHeaderButton {
                    headerHoverHint(hoveredHeaderButton)
                }
            }
            #endif
            bookingCount
        }
        .appFont(.caption)
        .foregroundStyle(BandText.secondary)
        .coordinateSpace(.named(TagFilterButton.rowSpace))
        .capturablePopover(isPresented: $model.showCustomPeriod, arrowEdge: .bottom) {
            CustomPeriodForm()
        }
    }

    #if os(macOS)
    private func headerHoverHint(_ hint: HeaderHoverHint) -> some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let inset = min(66 * textScale, width / 2)
            if hint.x >= 0, hint.x <= width, width > 0 {
                Text(verbatim: hint.title)
                    .appFont(.caption)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .foregroundStyle(Theme.text)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 5))
                    .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.border) }
                    .position(x: min(max(hint.x, inset), width - inset), y: -14 * textScale)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
    #endif

    /// The period menu (also above Sachwerte charts).
    private var periodMenu: some View { PeriodMenuButton().filterPill(active: model.period == .custom) }

    /// Category views: only the bookings of the chosen accounts (GitHub #406).
    private var categoryAccountMenu: some View {
        Menu {
            Toggle("Alle Konten", isOn: Binding(
                get: { model.categoryAccountIDs.isEmpty },
                set: { _ in model.categoryAccountFilter = [] }
            ))
            let groups = model.accountFilterGroups
            if groups.count > 1 {
                // Grouped like the sidebar (#357): a group's entry chooses all its accounts at once.
                ForEach(groups) { group in
                    Divider()
                    Toggle(isOn: Binding(
                        get: { model.isCategoryGroupChosen(group) },
                        set: { _ in model.toggleCategoryGroup(group) }
                    )) {
                        Label(group.name, systemImage: group.symbol)
                    }
                    ForEach(group.accounts, id: \.id) { categoryAccountToggle($0) }
                }
            } else {
                Divider()
                ForEach(model.accountFilterCandidates, id: \.id) { categoryAccountToggle($0) }
            }
        } label: {
            Label(model.categoryAccountFilterTitle,
                  systemImage: model.categoryAccountIDs.isEmpty ? "building.columns" : "building.columns.fill")
                .lineLimit(1).fixedSize(horizontal: true, vertical: false)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .filterPill(active: !model.categoryAccountIDs.isEmpty)
        .help("Nur Buchungen ausgewählter Konten anzeigen")
    }

    /// One account of the account menu.
    private func categoryAccountToggle(_ a: Account) -> some View {
        Toggle(isOn: Binding(
            get: { model.categoryAccountIDs.contains(a.id) },
            set: { _ in model.toggleCategoryAccount(a.id) }
        )) {
            Text(verbatim: a.bankName.isEmpty || a.name.localizedCaseInsensitiveContains(a.bankName) ? a.name : "\(a.name) · \(a.bankName)")
        }
    }

    /// Left of the period menu (#1469): in the category views the pin that binds the filters to this category (without
    /// it they are the global ones of all categories); in „Alle Konten“, groups, banks and accounts the switch that
    /// applies the account's filters to the sidebar's sums.
    @ViewBuilder
    private var categorySumsControl: some View {
        if model.showsCategorySumsPin {
            sumsToggle(isOn: model.shownCategoryPinned, symbol: "pin", filledSymbol: "pin.fill",
                       label: "Filter an diese Kategorie binden",
                       help: model.shownCategoryPinned
                           ? "Die Filter gehören nur zu dieser Kategorie und bleiben erhalten. Zum Lösen klicken: Dann gelten die Filter der Hauptkategorie, sonst die aller Kategorien."
                           : "Filter an diese Kategorie binden: Sie gelten hier, für ihre Summe in der Seitenleiste und für ihre Unterkategorien, bis eine selbst gebunden wird. Ohne Stecknadel gelten die Filter der Hauptkategorie, sonst die aller Kategorien.") {
                model.toggleCategoryPin()
            }
        } else if model.showsCategorySumsSwitch {
            sumsToggle(isOn: model.categorySumsFollowAccountFilter, symbol: "sidebar.left", filledSymbol: "sidebar.left",
                       label: "Filter auch in den Kategorien anwenden",
                       help: "Status, Buchungsart, Betrag, Tags, Konten und Zeitraum gelten auch für die Summen in der Seitenleiste") {
                model.categorySumsFollowAccountFilter.toggle()
            }
        }
    }

    /// The button at the size of the filter labels.
    private func sumsToggle(isOn: Bool, symbol: String, filledSymbol: String, label: LocalizedStringKey,
                            help: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Button(action: action) {
                Image(systemName: isOn ? filledSymbol : symbol)
                    .appFont(.body)
            }
            .buttonStyle(.borderless)
            .foregroundStyle(isOn ? Color.accentColor : Theme.secondary)
            .accessibilityLabel(label)
            .accessibilityAddTraits(isOn ? .isSelected : [])
            #if os(macOS)
            .accessibilityHint(Text(help))
            .modifier(HeaderHoverHelp(title: String(localized: "Kategoriesummen"), hint: $hoveredHeaderButton))
            #else
            .help(help)
            #endif
            #if os(iOS)
            Divider().frame(height: 20)
            #endif
        }
    }

    /// Amount range (#357): the pill opens the popover and shows the range while one is set;
    /// the cross next to it resets it with one click.
    @ViewBuilder
    private var amountFilterPill: some View {
        let filter = model.amountFilter
        HStack(spacing: 4) {
            // Looks like the account menu next to it: body size, primary colour, chevron.
            Button { showAmountFilter = true } label: {
                HStack(spacing: 4) {
                    if filter.isActive {
                        Label(filter.title, systemImage: "eurosign.circle.fill")
                            .sensitive(.amounts)
                    } else {
                        Label(filter.title, systemImage: "eurosign.circle")
                    }
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                }
                // system size like the menu pills beside it (menus do not follow the text size setting)
                .font(.app(.body))
                .foregroundStyle(Theme.text)
                .lineLimit(1).fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(.plain)
            .help("Nach Betrag filtern")
            if filter.isActive {
                Button { model.interactiveAmountFilter = AmountFilter() } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.borderless)
                .help("Betragsfilter zurücksetzen")
                .accessibilityLabel("Betragsfilter zurücksetzen")
            }
        }
        .fixedSize()
        .filterPill(active: filter.isActive)
    }

    #if os(iOS)
    /// The natural-language reading of the typed search phrase (`AppModel.naturalSearch`): what the
    /// list really searches, so the field itself keeps what the user typed. × searches literally.
    @ViewBuilder
    private var naturalSearchChip: some View {
        if let natural = model.naturalSearch {
            HStack(spacing: 4) {
                Image(systemName: "sparkle.magnifyingglass")
                if natural.keyword.isEmpty {
                    Text("Natürliche Suche")
                } else {
                    Text("Suche:")
                    Text(natural.keyword).sensitive()
                }
                Button { model.searchLiterally() } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.borderless)
                .help("Wörtlich nach dem eingegebenen Text suchen")
                .accessibilityLabel("Wörtlich suchen")
            }
            .appFont(.body)
            .foregroundStyle(Theme.text)
            .lineLimit(1)
            .fixedSize()
        }
    }
    #endif

    /// One-click filters (Golden Gate, #1866): the „Ohne Kategorie“ list and the status filter „Neu“.
    @ViewBuilder
    private var uncategorizedPill: some View {
        // like the sidebar: with a booking filter on there is no „Ohne Kategorie“ list
        if model.scope == .all {
            let active = model.sidebarSelection == .uncategorized
            Button { model.toggleUncategorizedPill() } label: {
                HStack(spacing: 3) {
                    Text(model.uncategorizedLabel).sensitive(.labels)
                    if let count = model.uncategorizedPillCount { Text(verbatim: "(\(count))") }
                }
                // system size like the filter pills beside it (same height as the pills with an icon)
                .font(.app(.body).weight(active ? .semibold : .medium))
                .lineLimit(1).fixedSize()
            }
            .buttonStyle(.plain)
            .filterPill(active: active, amber: true)
            .help(active ? "Zurück zur vorherigen Ansicht" : "Nur Buchungen ohne Kategorie zeigen")
        }
    }

    private var uncheckedPill: some View {
        let unchecked = model.statusFilter == .new
        return Button { model.toggleUncheckedPill() } label: {
            #if os(macOS)
            let title: LocalizedStringKey = "Ungeprüft"
            #else
            let title: LocalizedStringKey = "Nur ungeprüfte"
            #endif
            Text(title)
                .font(.app(.body).weight(unchecked ? .semibold : .medium))
                .lineLimit(1).fixedSize()
        }
        .buttonStyle(.plain)
        .filterPill(active: unchecked)
        .help("Nur ungeprüfte Buchungen zeigen")
    }

    private var filterControls: some View {
        HStack(spacing: 12) {
            #if os(macOS)
            periodMenu
            bookingFilterMenu
            FilterSlider(left: Text("Alle"),
                         right: Text(verbatim: model.uncategorizedLabel + (model.uncategorizedPillCount.map { " (\($0))" } ?? "")),
                         position: Binding(get: { model.sidebarSelection == .uncategorized ? 1 : -1 },
                                           set: { if ($0 == 1) != (model.sidebarSelection == .uncategorized) { model.toggleUncategorizedPill() } }))
                .disabled(model.scope != .all)
                .padding(.leading, 10)
            FilterSlider(left: Text("Geprüft"), right: Text("Ungeprüft"), hasMiddle: true,
                         position: Binding(get: { model.statusFilter == .checked ? -1 : model.statusFilter == .new ? 1 : 0 },
                                           set: { model.interactiveStatusFilter = $0 < 0 ? .checked : $0 > 0 ? .new : .all }))
                .padding(.leading, 10)
            documentsButton
            #else
            ForEach(BookingHeaderLayout.Item.allCases, id: \.self) { filterControl($0) }
            #endif
        }
    }

    @ViewBuilder
    private func filterControl(_ item: BookingHeaderLayout.Item) -> some View {
        switch item {
        case .categorySums: categorySumsControl
        case .period: periodMenu
        case .filters: bookingFilterMenu
        case .tags:
            #if os(macOS)
            // tags, accounts and amount are chosen in the filter menu; their pills show while they are set
            if model.showsTagFilter && model.tagFilter.isActive {
                TagFilterButton { tagButtonFrame = $0 }
                    .filterPill(active: model.tagFilter.isActive)
            }
            #endif
        case .accounts:
            if model.showsAccountFilter && model.accountFilterCandidates.count > 1 && !model.categoryAccountIDs.isEmpty { categoryAccountMenu }
        case .amount: if model.amountFilter.isActive { amountFilterPill }
        case .uncategorized: uncategorizedPill
        case .unchecked: uncheckedPill
        #if os(iOS)
        case .search: naturalSearchChip
        case .reset: resetFiltersButton
        #endif
        #if os(macOS)
        case .refreshAccount:
            headerIconButton("Aktualisieren", symbol: "arrow.clockwise") { model.requestSelectedAccountSync() }
                .disabled(model.selectedAccountForSync == nil)
        #endif
        case .documents: documentsButton
        case .analytics: EmptyView() // the tiles show in every account view; nothing to switch
        }
    }

    @ViewBuilder
    private var bookingFilterMenu: some View {
        @Bindable var model = model
        // One filter menu keeps the row narrow.
        Menu {
            #if !os(macOS)
            // Inline pickers show no title in a menu: name each group with a section header.
            Section("Status") {
                Picker("Status", selection: $model.interactiveStatusFilter) {
                    ForEach(StatusFilter.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
            Section("Buchungsart") {
                Picker("Buchungsart", selection: $model.interactiveDirectionFilter) {
                    ForEach(BookingDirection.ordered) { Text($0.title).tag($0) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }
            // subcategories always count into their main category; only their periods are a choice
            if model.showsSubcategoryFilter, model.offersSubcategoryPeriods {
                Section {
                    Toggle("Zeiträume der Unterkategorien verwenden", isOn: $model.interactiveUsesSubcategoryPeriods)
                }
            }
            #else
            if model.showsCategorySumsPin {
                Toggle("Filter an diese Kategorie binden", systemImage: "pin", isOn: Binding(
                    get: { model.shownCategoryPinned }, set: { _ in model.toggleCategoryPin() }))
            }
            #endif
            // everything that narrows the list in one place (tags, accounts, amount)
            Section {
                #if os(macOS)
                if model.showsTagFilter {
                    Button(model.tagFilter.isActive ? "Tags (aktiv) …" : "Tags …", systemImage: "tag") { model.showTagFilter = true }
                }
                #endif
                if model.showsAccountFilter && model.accountFilterCandidates.count > 1 {
                    categoryAccountMenu
                }
                Button(model.amountFilter.isActive ? "Betrag (aktiv) …" : "Betrag …", systemImage: "eurosign.circle") { showAmountFilter = true }
            }
            if model.hasActiveListFilters {
                Section {
                    Button("Alle Filter zurücksetzen", systemImage: "xmark.circle") { model.resetListFilters(inBackground: true) }
                }
            }
        } label: {
            #if os(iOS)
            if sizeClass == .compact {
                // icon only: the period menu label takes most of the width
                Image(systemName: activeFilterCount == 0 ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                    .accessibilityLabel(String(localized: "Filter"))
            } else {
                Label(activeFilterCount == 0 ? String(localized: "Filter") : String(localized: "Filter · \(activeFilterCount)"),
                      systemImage: activeFilterCount == 0 ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                    .lineLimit(1).fixedSize(horizontal: true, vertical: false)
            }
            #else
            Label(activeFilterCount == 0 ? String(localized: "Filter") : String(localized: "Filter · \(activeFilterCount)"),
                  systemImage: activeFilterCount == 0 ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                .lineLimit(1).fixedSize(horizontal: true, vertical: false)
            #endif
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .filterPill(active: activeFilterCount > 0)
        .help("Konten, Tags und Betrag")
        #if os(macOS)
        .background {
            Color.clear.capturablePopover(isPresented: $model.showTagFilter, arrowEdge: .bottom) { TagFilterPopover() }
        }
        #endif
        // the amount form opens from the menu, its arrow on the menu
        .capturablePopover(isPresented: $showAmountFilter, arrowEdge: .bottom) {
            AmountFilterForm(isPresented: $showAmountFilter)
        }
    }

    #if os(iOS)
    @ViewBuilder
    private var resetFiltersButton: some View {
        if model.hasActiveListFilters {
            // all list filters at once (#840); the period is a view choice and stays
            Button { model.resetListFilters(inBackground: true) } label: {
                Label("Filter zurücksetzen", systemImage: "xmark.circle")
                    .labelStyle(.iconOnly)
            }
            .buttonStyle(.borderless)
            .help("Alle Buchungsfilter zurücksetzen")
        }
    }
    #endif

    #if os(macOS)
    private func headerIconButton(_ title: LocalizedStringResource, symbol: String, active: Bool = false,
                                  action: @escaping () -> Void) -> some View {
        Button {
            hoveredHeaderButton = nil
            action()
        } label: {
            Label { Text(title) } icon: { Image(systemName: symbol) }
                .labelStyle(.iconOnly)
                .appFont(.title3)
                .frame(minWidth: 18 * textScale, minHeight: 18 * textScale)
                .filterPill(active: active)
        }
        .buttonStyle(.plain)
        .modifier(HeaderHoverHelp(title: String(localized: title), hint: $hoveredHeaderButton))
    }
    #endif

    @ViewBuilder
    private var documentsButton: some View {
        if let a = account {
            #if os(macOS)
            headerIconButton("Dokumente", symbol: "doc.text") { showDocuments = true }
                .capturableSheet(isPresented: $showDocuments) { AccountDocumentsSheet(account: a) }
            #else
            Button { showDocuments = true } label: {
                Label("Dokumente", systemImage: "doc.text")
                    .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                    .labelStyle(.iconOnly)
            }
            .buttonStyle(.borderless)
            .capturableSheet(isPresented: $showDocuments) { AccountDocumentsSheet(account: a) }
            #endif
        }
    }

    /// How many list filters are set (the period is a view choice, not counted).
    private var activeFilterCount: Int {
        var set = [model.tagFilter.isActive, !model.categoryAccountIDs.isEmpty, model.amountFilter.isActive]
        #if !os(macOS)
        set += [model.statusFilter != .all, model.directionFilter != .all] // Mac: the slider and the tab show them
        #endif
        return set.filter { $0 }.count
    }

    @ViewBuilder
    private var bookingCount: some View {
        #if os(iOS)
        if sizeClass != .compact {
            Text("\(model.bookingCountLabel) Buchungen")
                .appFont(.caption)
                .foregroundStyle(BandText.secondary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        #else
        Text("\(model.bookingCountLabel) Buchungen")
            .appFont(.caption)
            .foregroundStyle(BandText.secondary)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
        #endif
    }
}

#if os(macOS)
/// Keep complete account details that fit, starting at the left. A divider belongs to the detail after it.
struct BookingHeaderDetailsLayout: Layout {
    let spacing: CGFloat

    func visibleCount(widths: [CGFloat], availableWidth: CGFloat) -> Int {
        var usedWidth: CGFloat = 0
        for (index, width) in widths.enumerated() {
            usedWidth += (index == 0 ? 0 : spacing) + width
            if usedWidth > availableWidth { return index }
        }
        return widths.count
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let count = visibleCount(widths: sizes.map(\.width), availableWidth: proposal.width ?? .infinity)
        let visible = sizes.prefix(count)
        let width = visible.reduce(0) { $0 + $1.width } + CGFloat(max(0, count - 1)) * spacing
        return CGSize(width: width, height: visible.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let widths = subviews.map { $0.sizeThatFits(.unspecified).width }
        // The layout is clipped. Park the hidden details beyond the clipping edge.
        let count = visibleCount(widths: widths, availableWidth: bounds.width)
        var x = bounds.minX
        for (index, subview) in subviews.enumerated() {
            let origin = index < count ? x : bounds.maxX + 1
            subview.place(at: CGPoint(x: origin, y: bounds.midY), anchor: .leading, proposal: .unspecified)
            x += widths[index] + spacing
        }
    }
}

private struct HeaderHoverHint {
    static let space = "booking-header-hover"
    let title: String
    let x: CGFloat
}

/// Draw the hint outside the horizontal scroll view so it can extend above the buttons.
private struct HeaderHoverHelp: ViewModifier {
    let title: String
    @Binding var hint: HeaderHoverHint?

    func body(content: Content) -> some View {
        content
            .onContinuousHover(coordinateSpace: .named(HeaderHoverHint.space)) { phase in
                switch phase {
                case .active(let position):
                    if hint?.title != title { hint = HeaderHoverHint(title: title, x: position.x) }
                case .ended:
                    clearHint()
                }
            }
            .onDisappear(perform: clearHint)
    }

    private func clearHint() {
        if hint?.title == title { hint = nil }
    }
}
#endif

/// A filter control of the header row as a pill (Golden Gate): a quiet grey rounded tile, filled
/// with the accent colour and drawn in white while the filter narrows the list.
/// The amber variant marks „Ohne Kategorie“: amber text on an amber tint, solid amber with dark text while active.
private struct FilterPill: ViewModifier {
    let active: Bool
    var amber = false

    private static let amberFill = Color(red: 245 / 255, green: 158 / 255, blue: 11 / 255)

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        let text: Color = amber ? (active ? Color(red: 2 / 255, green: 6 / 255, blue: 23 / 255) : Theme.warning)
            : (active ? Theme.signal : Theme.text)
        let fill: Color = amber ? Self.amberFill.opacity(active ? 1 : 0.18)
            : (active ? Theme.signal.opacity(0.16) : Theme.neutralTile)
        content
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .tint(active || amber ? text : nil)
            .foregroundStyle(text)
            .background(shape.fill(fill))
            .contentShape(shape)
            .accessibilityAddTraits(active ? .isSelected : [])
    }
}

private extension View {
    func filterPill(active: Bool, amber: Bool = false) -> some View { modifier(FilterPill(active: active, amber: amber)) }
}

/// The period menu of the stream header and the depot view. A depot has no pay cycle, so it hides
/// "since last salary" there and names the period it really uses.
struct PeriodMenuButton: View {
    @Environment(AppModel.self) private var model
    var forDepot = false
    /// Next to the chart's period chips (`ChartPeriodChips`): only the calendar while a chip names the period.
    var iconOnly = false

    var body: some View {
        @Bindable var model = model
        Menu {
            // sections as in the usual period menus (#382), each an inline picker on the same selection
            ForEach(Array(Period.menu().enumerated()), id: \.offset) { _, section in
                Picker("Zeitraum", selection: $model.interactivePeriod) {
                    ForEach(section.filter { !(forDepot && $0 == .sinceSalary) }) { Text($0.title).tag($0) }
                }
                .pickerStyle(.inline)
                Divider()
            }
            // A Toggle gives the native menu checkmark while the custom range is active;
            // choosing it always opens the date dialog.
            Toggle(isOn: Binding(get: { model.period == .custom }, set: { _ in model.showCustomPeriod = true })) {
                if model.period == .custom {
                    Text("Benutzerdefiniert: \(model.periodTitle) …")
                } else {
                    Text("Benutzerdefiniert …")
                }
            }
        } label: {
            // Single period control (GitHub #102): the menu is the only selector,
            // so it always shows the active range.
            let title = forDepot ? model.depotPeriodTitle : model.shownPeriod.title
            if iconOnly {
                Image(systemName: "calendar").accessibilityLabel(Text("Weitere Zeiträume, aktuell: \(title)"))
            } else {
                Label(title, systemImage: "calendar")
                    .lineLimit(1)
            }
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }
}

/// „Frei verfügbar“ in the header KPIs: income less consumption and investments, all three
/// positive sums of one currency (`SelectionFlow` / `CurrencyFlow`).
enum FreeCash {
    static func cents(income: Int64, consumption: Int64, invested: Int64) -> Int64 {
        income - consumption - invested
    }
}

struct KPI: View {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    let value: String
    let tint: Color
    /// Tile opens a detail view: shows a chevron next to the title.
    var disclosure = false
    var subtitleIsSensitive = false
    /// Amounts in currencies other than EUR, which `value` leaves out (#1049).
    var extra: String?
    /// In the booking header, let the row reflow to make space for the amount.
    var keepsAmountsVisible = false

    var body: some View {
        // Title and amount sit at a fixed distance and the title keeps to one line, so the
        // amounts of all tiles line up (HIG: align elements, consistent spacing).
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 3) {
                Text(title).appFont(.caption, weight: .medium).foregroundStyle(BandText.secondary)
                    .lineLimit(1)
                    // header: its full width counts, so `ViewThatFits` reflows instead of cutting it
                    .fixedSize(horizontal: keepsAmountsVisible, vertical: false)
                if disclosure {
                    Image(systemName: "chevron.right")
                        .appFont(.caption2, weight: .bold).imageScale(.small)
                        .foregroundStyle(BandText.tertiary)
                        .accessibilityHidden(true)
                }
            }
            Text(value).appFont(.title3, weight: .semibold, monospacedDigit: true).foregroundStyle(tint)
                .lineLimit(1).minimumScaleFactor(0.75)
                .fixedSize(horizontal: keepsAmountsVisible, vertical: false)
                .sensitive(.amounts)
            if let extra {
                Text("Zusätzlich: \(extra)")
                    .appFont(.caption2, monospacedDigit: true).foregroundStyle(BandText.secondary)
                    .lineLimit(keepsAmountsVisible ? nil : 1)
                    .fixedSize(horizontal: false, vertical: keepsAmountsVisible)
                    .sensitive(.amounts)
                    .help("Weitere Währungen werden nicht umgerechnet und nicht in die Summe einbezogen.")
            }
            Spacer(minLength: 2)
            Text(subtitle).appFont(.caption2).foregroundStyle(BandText.tertiary)
                .lineLimit(2)
                .sensitive(subtitleIsSensitive ? [.personal, .amounts] : [])
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct BalanceChart: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// On the list's slate header band the balance is drawn in white, like chalk on a board.
    @Environment(\.onHeaderBand) private var onBand
    @Environment(\.headerBandTone) private var bandTone
    @Environment(\.surfaceStyle) private var surfaceStyle
    @AppStorage(HeaderBand.defaultsKey) private var bandHex = ""
    private var ink: Color { Theme.accent }
    let points: [DailyBalance]
    /// The expected balance from today on (dashed, after the balance line); empty = no forecast.
    var forecast: [ForecastData.Point] = []
    /// The header chart offers the forecast switch in its menu (not the wealth chart).
    var offersForecast = false
    /// What of the forecast is drawn (the options below the chart).
    var showsBand = true
    var showsLowest = true
    /// Share of the plot width the forecast takes (0 = its true length in days); dragging the
    /// „Heute“ line changes it, the forecast keeps all its days (they are drawn closer together).
    var forecastShare: Double = 0
    var onForecastShare: ((Double) -> Void)? = nil
    /// Marks the day at the top of the scrolled booking list (the header chart; not on the start page).
    var followsList = true
    /// Currency of the points (the header chart: `AppModel.historyCurrency`).
    var currency = "EUR"
    var usesLargerAxisLabels = false
    var preferredChartHeight: CGFloat? = nil
    @State private var liveShare: Double?
    /// Click on a day (jump to its bookings or pin a reference date).
    var onSelect: ((Date) -> Void)? = nil
    /// Click callback receiving the represented date range `(start, last)` (same day in line mode,
    /// full bucket span in bar mode). Takes precedence over `onSelect` when set.
    var onSelectRange: ((Date, Date) -> Void)? = nil
    /// Optional pinned reference date (ISO `YYYY-MM-DD`, e.g. Wealth Stichtag).
    var selectedDate: String? = nil
    /// Custom VoiceOver hint/action labels when selecting a date does something other than jumping to bookings.
    var selectAccessibilityHint: String? = nil
    var selectAccessibilityAction: LocalizedStringKey = "Buchungen dieses Tages zeigen"
    /// Optional callback invoked when Esc is pressed on the focused chart while no hover readout is active.
    var onEscape: (() -> Void)? = nil
    /// Day or bar under the mouse pointer. Only the overlay and the accessibility value read it,
    /// each in a view of its own: a hover step redraws the marker without re-running `body`,
    /// where Charts re-evaluates every mark (up to ~1800 on long histories, every frame).
    @State private var hover = Hover()
    @AppStorage(BalanceChartStyle.defaultsKey) private var style: BalanceChartStyle = .line
    @AppStorage(BalanceBarUnit.defaultsKey) private var barUnit: BalanceBarUnit = .automatic

    /// Width of the chart: the x-axis spaces its labels by it (no overlapping years). A reference,
    /// so a new width is no state change: a sidebar animation or window resize changes it every
    /// frame, and each body run makes Charts rebuild the chart.
    @State private var chartWidth = ChartWidth()
    /// Label spacing at the last width: the only state the width changes, so the body runs
    /// again only when the labels move.
    @State private var xStride = 0
    /// Height of the chart: the y-axis keeps its labels apart by it (large text in a small chart).
    @State private var chartHeight: CGFloat = 0

    private final class ChartWidth {
        var value: CGFloat = 600
    }

    @Observable fileprivate final class Hover {
        /// Day under the mouse pointer (hover readout: date + balance).
        var point: Point?
        /// Bar under the mouse pointer (bar style: month/day + average balance).
        var bar: BalanceBucket?
    }

    /// A point of `AreaPlot`/`LinePlot`. `floor` is the area's lower edge, the same in every
    /// point: the plots take only key paths.
    private struct PlotPoint {
        let date: Date
        let euros: Double
        let floor: Double
    }

    private struct BandPoint {
        let date: Date
        let low: Double
        let high: Double
    }

    fileprivate struct Point: Identifiable, Equatable {
        let id: Int
        let date: Date
        let cents: Int64
        var euros: Double { Double(cents) / 100 } // display only; data stays in cents
    }

    /// The chart's first render compiles Metal shaders (gradient + mask, ~1 s on a cold start),
    /// so it is mounted one run-loop tick + a short delay after the list and cards are shown.
    /// Only the first time: a chart rebuilt later (e.g. depot -> giro) shows at once.
    @State private var mounted = BalanceChart.shadersWarm
    @MainActor private static var shadersWarm = false

    var body: some View {
        Group {
            if showsReadoutAbovePlot {
                VStack(alignment: .leading, spacing: 4) {
                    ObservationScope { readoutAbovePlot }
                        .accessibilityHidden(true)
                    plotContent
                }
            } else {
                plotContent
            }
        }
        .task {
            guard !mounted else { return }
            try? await Task.sleep(nanoseconds: 250_000_000)
            StartupClock.mark("BalanceChart mounting")
            mounted = true
            Self.shadersWarm = true
        }
    }

    private var plotContent: some View {
        Group {
            if mounted { chartBody } else { Color.clear }
        }
        .frame(height: preferredChartHeight)
    }

    private var showsReadoutAbovePlot: Bool {
        usesLargerAxisLabels && dynamicTypeSize >= .accessibility4
    }

    @ViewBuilder private var readoutAbovePlot: some View {
        if drawStyle == .bars {
            if let bar = hover.bar ?? followedBar(in: buckets, unit: resolvedBarUnit) {
                readout(barTitle(bar), prefix: "Ø ", cents: bar.averageCents)
            }
        } else if let point = hover.point ?? followedPoint(in: pts) {
            readout(point.date.formatted(Self.dayFormat), cents: point.cents)
        }
    }

    /// Prepared once per data change, not on every redraw: a scroll or hover step only moves the
    /// marker, and parsing thousands of days each time made it stutter. Filled while the body
    /// is evaluated (a reference type, so no state change), keyed on the data it was built
    /// from: a frame never pairs new `points` with arrays of the old ones.
    private final class Prepared {
        var key = 0
        var unit: BalanceBarUnit?
        var pts: [Point] = []
        /// `pts` thinned to what the chart width can show (extremes of each stretch kept).
        var drawn: [Point] = []
        /// `drawn` at `dayMiddle`.
        var plotted: [PlotPoint] = []
        /// Lowest and highest balance (axis labels) and the padded y-scale around them.
        var low = 0.0
        var high = 1.0
        var yDomain: ClosedRange<Double> {
            let pad = max((high - low) * 0.15, 1)
            return (low - pad)...(high + pad)
        }
        /// Whole days from the first point to the last: the x-scale `unit: .day` marks get.
        var xDomain: ClosedRange<Date> = Date.distantPast...Date.distantPast
        var buckets: [BalanceBucket] = []
        /// The forecast at `dayMiddle` (its `floor` is unused).
        var ahead: [PlotPoint] = []
        /// The band around it.
        var band: [BandPoint] = []
        var today: Date?
        var compressed = false
        var aheadMonths: [(date: Date, label: String)] = []
    }
    @State private var prepared = Prepared()

    /// How much closer the forecast's days are drawn than the past ones (1 = the same).
    static func forecastFactor(share: Double, pastDays: Double, aheadDays: Double) -> Double {
        guard share > 0, share < 1, pastDays > 0, aheadDays > 0 else { return 1 }
        return pastDays * share / (1 - share) / aheadDays
    }

    /// A year of days is drawn in full: 367 (both ends and a leap day), rounded up to whole
    /// stretches of `thinned`. Longer histories are thinned, where the hover marker may sit off
    /// the line. Charts lays out every point again at each new width (sidebar animation, window
    /// resize), so the count sets the cost of each such frame.
    private static let maxDrawnPoints = 368

    /// Where `unit: .day` marks put a day, and so where the plots and the marker do.
    private static func dayMiddle(_ date: Date) -> Date {
        Calendar.current.dateInterval(of: .day, for: date).map { $0.start + $0.duration / 2 } ?? date
    }

    /// The day under `x` (days are drawn across their whole span), else the nearest one.
    private static func day(atX x: CGFloat, proxy: ChartProxy, in all: [Point]) -> Point? {
        guard let date: Date = proxy.value(atX: x) else { return nil }
        let start = Calendar.current.startOfDay(for: date)
        return all.min { abs($0.date.timeIntervalSince(start)) < abs($1.date.timeIntervalSince(start)) }
    }

    /// "Mo. 9. Nov. 2026": the marker readout and the day bar's title.
    private static let dayFormat = Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.abbreviated).year()

    /// Cheap fingerprint of `points`: length, ends and the sum of all balances.
    private var dataKey: Int {
        var h = Hasher()
        h.combine(points.count)
        h.combine(points.first?.date)
        h.combine(points.last?.date)
        h.combine(points.reduce(Int64(0)) { $0 &+ $1.balanceCents })
        h.combine(forecast.count)
        h.combine(Int(((liveShare ?? forecastShare) * 1000).rounded()))
        h.combine(forecast.reduce(Int64(0)) { $0 &+ $1.cents })
        return h.finalize()
    }

    private var current: Prepared {
        let key = dataKey
        if prepared.key != key || prepared.unit == nil {
            let all: [Point] = points.enumerated().compactMap { i, p in
                DateText.date(p.date).map { Point(id: i, date: $0, cents: p.balanceCents) }
            }
            prepared.pts = all
            prepared.drawn = Self.thinned(all, to: Self.maxDrawnPoints)
            let ahead = forecast.flatMap { [Double($0.lowCents ?? $0.cents) / 100, Double($0.highCents ?? $0.cents) / 100] }
            prepared.low = (all.map(\.euros) + ahead).min() ?? 0
            prepared.high = (all.map(\.euros) + ahead).max() ?? 1
            // the forecast's days, drawn closer together when it takes a smaller share of the width
            let todayMid = forecast.first.flatMap { DateText.date($0.day) }.map(Self.dayMiddle)
            let pastDays = all.first.flatMap { f in todayMid.map { $0.timeIntervalSince(f.date) / 86_400 } } ?? 0
            let factor = Self.forecastFactor(share: liveShare ?? forecastShare, pastDays: pastDays, aheadDays: Double(max(forecast.count - 1, 1)))
            func place(_ k: Int) -> Date? { todayMid.map { $0.addingTimeInterval(Double(k) * 86_400 * factor) } }
            prepared.ahead = forecast.enumerated().compactMap { k, f in place(k).map { PlotPoint(date: $0, euros: Double(f.cents) / 100, floor: 0) } }
            prepared.band = forecast.enumerated().compactMap { k, f in
                place(k).map { BandPoint(date: $0, low: Double(f.lowCents ?? f.cents) / 100, high: Double(f.highCents ?? f.cents) / 100) }
            }
            prepared.today = todayMid
            prepared.compressed = factor != 1
            // month starts in the forecast, at their drawn place (the axis labels only the past then)
            prepared.aheadMonths = factor == 1 ? [] : forecast.enumerated().compactMap { k, f in
                guard k > 0, f.day.hasSuffix("-01"), let d = DateText.date(f.day), let x = place(k) else { return nil }
                return (x, d.formatted(.dateTime.month(.abbreviated)))
            }
            let floor = prepared.yDomain.lowerBound
            prepared.plotted = prepared.drawn.map { PlotPoint(date: Self.dayMiddle($0.date), euros: $0.euros, floor: floor) }
            let calendar = Calendar.current
            if let first = all.first.flatMap({ calendar.dateInterval(of: .day, for: $0.date) }),
               let last = all.last.flatMap({ calendar.dateInterval(of: .day, for: $0.date) }) {
                // the forecast widens the axis to its last day
                let end = prepared.ahead.last.map { max($0.date.addingTimeInterval(43_200), last.end) } ?? last.end
                prepared.xDomain = first.start...end
            } else {
                let today = calendar.startOfDay(for: .now)
                prepared.xDomain = today...today
            }
            prepared.key = key
            prepared.unit = nil
        }
        if prepared.unit != barUnit {
            prepared.buckets = BalanceBuckets.make(points, unit: barUnit)
            prepared.unit = barUnit
        }
        return prepared
    }

    private var pts: [Point] { current.pts }
    private var buckets: [BalanceBucket] { current.buckets }

    /// Keeps first, lowest, highest and last point of each stretch, so peaks and dips survive.
    private static func thinned(_ all: [Point], to limit: Int) -> [Point] {
        guard all.count > limit else { return all }
        let stretches = limit / 4
        let size = Double(all.count) / Double(stretches)
        var out: [Point] = []
        out.reserveCapacity(limit + 8)
        for k in 0..<stretches {
            let s = Int(Double(k) * size), e = min(all.count, Int(Double(k + 1) * size))
            guard s < e else { continue }
            let slice = all[s..<e]
            guard let lo = slice.min(by: { $0.cents < $1.cents }), let hi = slice.max(by: { $0.cents < $1.cents }) else { continue }
            for p in [slice[s], lo, hi, slice[e - 1]].sorted(by: { $0.id < $1.id }) where out.last?.id != p.id { out.append(p) }
        }
        return out
    }

    /// Point of the day at the top of the scrolled booking list (#593): that day's closing
    /// balance, or the latest earlier one when the day has no point of its own.
    private func followedPoint(in all: [Point]) -> Point? {
        guard let day = model.scrollFocusDay, let date = DateText.date(day) else { return nil }
        return all.last { $0.date <= date } ?? all.first
    }

    private var resolvedBarUnit: BalanceBarUnit { barUnit.resolved(dayCount: points.count) }

    /// What this chart draws: the header shows the pie and hides the chart itself (#634),
    /// so everything but bars is the line here (also for depots, which have no pie).
    private var drawStyle: BalanceChartStyle { style == .bars ? .bars : .line }

    /// Keyboard: ←/→ walk the days (bars: the months), the hover readout follows; Return jumps
    /// to the bookings, Esc ends. VoiceOver: summary, adjustable by day / bar.
    @FocusState private var chartFocused: Bool

    private func step(_ delta: Int) {
        if drawStyle == .bars {
            let all = buckets
            guard !all.isEmpty else { return }
            let current = hover.bar.map(\.id) ?? (delta > 0 ? -1 : all.count)
            hover.bar = all[min(max(current + delta, 0), all.count - 1)]
            return
        }
        let all = pts
        guard !all.isEmpty else { return }
        let current = hover.point.flatMap { h in all.firstIndex { $0.id == h.id } } ?? (delta > 0 ? -1 : all.count)
        hover.point = all[min(max(current + delta, 0), all.count - 1)]
    }

    private var summary: String {
        let all = pts
        guard let first = all.first, let last = all.last,
              let low = all.min(by: { $0.cents < $1.cents }), let high = all.max(by: { $0.cents < $1.cents }) else {
            return String(localized: "Keine Daten")
        }
        let d = Date.FormatStyle.dateTime.day().month(.wide)
        let cur = currency
        return String(localized: "Von \(Money.format(first.cents, currency: cur)) am \(first.date.formatted(d)) auf \(Money.format(last.cents, currency: cur)) am \(last.date.formatted(d)). Tiefststand \(Money.format(low.cents, currency: cur)) am \(low.date.formatted(d)), Höchststand \(Money.format(high.cents, currency: cur)) am \(high.date.formatted(d)).")
    }

    private var currentValue: String {
        if drawStyle == .bars, let b = hover.bar {
            return String(localized: "\(barTitle(b)): Ø \(Money.format(b.averageCents, currency: currency)), Ende \(Money.format(b.closingCents, currency: currency))")
        }
        guard let h = hover.point else { return summary }
        return "\(h.date.formatted(.dateTime.weekday(.wide).day().month(.wide))): \(Money.format(h.cents, currency: currency))"
    }

    private func barTitle(_ b: BalanceBucket) -> String {
        switch resolvedBarUnit {
        case .year: b.start.formatted(.dateTime.year())
        case .quarter: b.start.formatted(.dateTime.quarter().year())
        case .month: b.start.formatted(.dateTime.month(.wide).year())
        case .day, .automatic: b.start.formatted(Self.dayFormat)
        }
    }

    /// Long histories label years, otherwise months; the year separators mark each January 1st.
    private func spanDays(_ first: Date?, _ last: Date?) -> Double {
        guard let first, let last else { return 0 }
        return last.timeIntervalSince(first) / 86_400
    }

    /// Days the x-axis covers in the drawn style.
    private var xSpan: Double {
        drawStyle == .bars ? spanDays(buckets.first?.start, buckets.last?.last)
            : spanDays(pts.first?.date, current.ahead.last?.date ?? pts.last?.date)
    }

    /// Keeps `xStride` at the spacing the axis draws. A new span or text size changes the drawn
    /// spacing without a width change; a stale value could then swallow the next real change.
    private func syncXStride() {
        let count = labelStride(span: xSpan)
        if count != xStride { xStride = count }
    }

    private func clearHover() { hover.point = nil; hover.bar = nil }

    private var hasSelectionHandler: Bool { onSelect != nil || onSelectRange != nil }

    private func emitSelection(start: Date, last: Date) {
        if let onSelectRange { onSelectRange(start, last) } else { onSelect?(last) }
    }

    /// Jumps to the bookings (or selects the Stichtag) of the hovered day / bar; false if nothing is hovered.
    @discardableResult private func selectHovered() -> Bool {
        guard hasSelectionHandler else { return false }
        switch drawStyle {
        case .bars:
            guard let b = hover.bar else { return false }
            emitSelection(start: b.start, last: b.last)
        default:
            guard let h = hover.point else { return false }
            emitSelection(start: h.date, last: h.date)
        }
        return true
    }

    @ViewBuilder private var chartBody: some View {
        interactiveChart
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Saldoverlauf")
            .modifier(HoverObservers(hover: hover, value: { currentValue }))
            .accessibilityHint(!hasSelectionHandler ? "" : (selectAccessibilityHint ?? String(localized: "Pfeiltasten wählen einen Tag, Eingabe zeigt seine Buchungen.")))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: step(1)
                case .decrement: step(-1)
                @unknown default: break
                }
            }
            .accessibilityAction(named: selectAccessibilityAction) { selectHovered() }
            .accessibilityChartDescriptor(BalanceChartDescriptor(points: pts.map { ($0.date, $0.euros) }, currency: currency))
    }

    @ViewBuilder private var interactiveChart: some View {
        // reads `xStride`, so a new spacing runs the body again
        let _ = xStride
        Group {
            if drawStyle == .bars { barChart } else { lineChart }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
            chartWidth.value = width
            syncXStride()
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { chartHeight = $0 }
        .onChange(of: points.first?.date) { _, _ in clearHover() }
        .onChange(of: points.count) { _, _ in clearHover() }
        .onChange(of: xSpan) { _, _ in syncXStride() }
        .onChange(of: axisLabelScale) { _, _ in syncXStride() }
        .onChange(of: style) { _, _ in clearHover() }
        .onChange(of: barUnit) { _, _ in hover.bar = nil }
        .onDisappear {
            model.chartHoverDay = nil
            #if os(macOS)
            model.chartHasKeyboardFocus = false
            #endif
        }
        .contextMenu { styleMenu }
        #if os(macOS)
        .focusable(interactions: .edit)
        .focused($chartFocused)
        .onKeyPress(.leftArrow) { step(-1); return .handled }
        .onKeyPress(.rightArrow) { step(1); return .handled }
        .onKeyPress(.return) { selectHovered() ? .handled : .ignored }
        .onKeyPress(.escape) {
            let hadHover = hover.point != nil || hover.bar != nil
            if hadHover { clearHover() }
            if let onEscape {
                onEscape()
                return .handled
            }
            return hadHover ? .handled : .ignored
        }
        .onChange(of: chartFocused) { _, focused in
            if !focused { clearHover() }
            model.chartHasKeyboardFocus = focused
        }
        #endif
    }

    /// Right click (long press on iOS): switch between line and bars right at the chart.
    @ViewBuilder private var styleMenu: some View {
        ChartStyleInlinePicker()
        if drawStyle == .line && offersForecast {
            Menu("Prognose") { ForecastToggle() }
        }
        if drawStyle == .bars {
            Picker("Balken je", selection: $barUnit) {
                ForEach(BalanceBarUnit.balanceCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.inline)
        }
    }

    // MARK: line

    /// Pinned reference point when `selectedDate` lies inside the plotted span.
    private func selectedPoint(in all: [Point]) -> Point? {
        guard let selectedDate, let date = DateText.date(selectedDate),
              let first = all.first, let last = all.last,
              date >= first.date, date <= last.date else { return nil }
        return all.last { $0.date <= date } ?? all.first
    }

    /// Persistent indicator for the pinned `selectedDate` in the line chart overlay.
    @ViewBuilder private func selectedLineMarker(in all: [Point], proxy: ChartProxy, geo: GeometryProxy) -> some View {
        if let m = selectedPoint(in: all), let plot = proxy.plotFrame,
           let x = proxy.position(forX: Self.dayMiddle(m.date)), let y = proxy.position(forY: m.euros) {
            let frame = geo[plot]
            ZStack(alignment: .topLeading) {
                Rectangle().fill(ink.opacity(0.75))
                    .frame(width: 1.5, height: frame.height)
                    .offset(x: frame.minX + x - 0.75, y: frame.minY)
                Circle().fill(ink)
                    .overlay(Circle().stroke(Theme.card, lineWidth: 1.5))
                    .frame(width: 9, height: 9)
                    .offset(x: frame.minX + x - 4.5, y: frame.minY + y - 4.5)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .allowsHitTesting(false)
        }
    }

    /// Marker for the hovered day, else the day at the top of the scrolled list. Drawn in the
    /// overlay, outside the chart's marks, so moving it does not rebuild the line.
    @ViewBuilder private func marker(in all: [Point], proxy: ChartProxy, geo: GeometryProxy) -> some View {
        if let m = hover.point ?? (followsList ? followedPoint(in: all) : nil), let plot = proxy.plotFrame,
           let x = proxy.position(forX: Self.dayMiddle(m.date)), let y = proxy.position(forY: m.euros) {
            let frame = geo[plot]
            let left = m.id * 2 > all.count
            ZStack(alignment: .topLeading) {
                Rectangle().fill(Theme.secondary.opacity(0.45))
                    .frame(width: 1, height: frame.height)
                    .offset(x: frame.minX + x, y: frame.minY)
                Circle().fill(ink).frame(width: 6, height: 6)
                    .offset(x: frame.minX + x - 3, y: frame.minY + y - 3)
                    .zIndex(usesLargerAxisLabels ? 1 : 0)
                if !showsReadoutAbovePlot {
                    PlotReadoutLayout(plot: frame, before: x, after: x, left: left, constrainsWidth: usesLargerAxisLabels) {
                        readout(m.date.formatted(Self.dayFormat), cents: m.cents, plotWidth: frame.width)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .allowsHitTesting(false)
        }
    }

    private static let lineStroke = StrokeStyle(lineWidth: 1.5)

    /// Area and line of the balance: one plot each instead of two marks per point, because Charts
    /// builds every mark again at each new width.
    ///
    /// Deliberately not a `@ChartContentBuilder`: `buildPartialBlock` is obsoleted from macOS 15 /
    /// iOS 18 on, and the Xcode on the CI runner (macos-26 image) still picks it for such a block
    /// and rejects it ("'buildPartialBlock(first:)' is unavailable"). Newer compilers accept that
    /// code, so a local build passing proves nothing. Here the plots are joined with an explicit
    /// call to the `buildBlock` of macOS 15.
    private static func balanceSeries(_ cur: Prepared) -> AnyChartContent {
        let area = AreaPlot(cur.plotted, x: .value("Tag", \.date), yStart: .value("Min", \.floor), yEnd: .value("Saldo", \.euros))
            .foregroundStyle(Theme.chartAreaFill)
            .interpolationMethod(.monotone)
        let line = LinePlot(cur.plotted, x: .value("Tag", \.date), y: .value("Saldo", \.euros))
            .foregroundStyle(Theme.accent)
            .lineStyle(lineStroke)
            .interpolationMethod(.monotone)
        return AnyChartContent(erasing: ChartContentBuilder.buildBlock(area, line))
    }

    @ViewBuilder private var lineChart: some View {
        let cur = current
        let pts = cur.pts
        let yDomain = cur.yDomain
        let years = pts.first.flatMap { f in pts.last.map { BalanceBuckets.yearStarts(from: f.date, to: $0.date) } } ?? []
        Chart {
            ForEach(years, id: \.self) { y in
                RuleMark(x: .value("Jahr", y))
                    .foregroundStyle(Theme.tertiary.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
            }
            Self.balanceSeries(cur)
            if !cur.ahead.isEmpty {
                // the forecast: a light area and a dashed line from today on, the lowest day marked
                // the band: where the balance will likely be (wider further out)
                ForEach(Array((showsBand ? cur.band : []).enumerated()), id: \.offset) { _, b in
                    AreaMark(x: .value("Tag", b.date), yStart: .value("Von", b.low), yEnd: .value("Bis", b.high),
                             series: .value("Art", "Spanne"))
                        .foregroundStyle(Theme.accent.opacity(0.12))
                        .interpolationMethod(.linear)
                }
                ForEach(Array(cur.ahead.enumerated()), id: \.offset) { _, p in
                    LineMark(x: .value("Tag", p.date), y: .value("Erwartet", p.euros), series: .value("Art", "Prognose"))
                        .foregroundStyle(Theme.accent)
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        .interpolationMethod(.linear)
                }
                if let first = cur.ahead.first {
                    RuleMark(x: .value("Heute", first.date))
                        .foregroundStyle(Theme.tertiary.opacity(0.5))
                        .annotation(position: .top, alignment: .leading, spacing: 0, // right of the line: the day's readout stands left of it
                                    overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                            Text("Heute").appFont(.caption2, weight: .semibold).foregroundStyle(Theme.accent).fixedSize()
                        }
                }
                ForEach(Array(cur.aheadMonths.enumerated()), id: \.offset) { _, m in
                    RuleMark(x: .value("Monat", m.date))
                        .foregroundStyle(Theme.tertiary.opacity(0.25))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
                        .annotation(position: .bottom, alignment: .leading, spacing: 4,
                                    overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                            Text(verbatim: m.label).appFont(.caption2).foregroundStyle(Theme.tertiary).fixedSize()
                        }
                }
                if showsLowest, let low = cur.ahead.min(by: { $0.euros < $1.euros }) {
                    PointMark(x: .value("Tag", low.date), y: .value("Erwartet", low.euros))
                        .foregroundStyle(Self.lowestColor)
                        .symbolSize(40)
                        #if os(iOS)
                        .annotation(position: .bottom, spacing: 2,
                                    overflowResolution: .init(x: .fit(to: .plot), y: .fit(to: .plot))) {
                            Text("tiefster Stand \(Money.format(Int64(low.euros * 100)))")
                                .appFont(.caption2, monospacedDigit: true).foregroundStyle(Theme.warning).fixedSize()
                                .sensitive(.amounts)
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(Theme.card.opacity(0.85), in: RoundedRectangle(cornerRadius: 4))
                        }
                        #endif
                }
            }
        }
        .chartXScale(domain: cur.xDomain)
        .chartYScale(domain: yDomain)
        .chartYAxis { yAxis(min: cur.low, max: cur.high, domain: yDomain) }
        .chartXAxis { xAxis(span: xSpan, until: cur.compressed ? cur.today : nil) }
        .chartOverlay { proxy in
            GeometryReader { geo in
                selectedLineMarker(in: pts, proxy: proxy, geo: geo)
                ObservationScope { marker(in: pts, proxy: proxy, geo: geo) }
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let location):
                            guard let plot = proxy.plotFrame else { return }
                            let nearest = Self.day(atX: location.x - geo[plot].origin.x, proxy: proxy, in: pts)
                            if nearest != hover.point { hover.point = nearest }
                        case .ended:
                            hover.point = nil
                        }
                    }
                    .onTapGesture { location in
                        guard hasSelectionHandler, let plot = proxy.plotFrame,
                              let nearest = Self.day(atX: location.x - geo[plot].origin.x, proxy: proxy, in: pts)
                        else { return }
                        emitSelection(start: nearest.date, last: nearest.date)
                    }
                // grip on the „Heute“ line: drag it right to give the forecast less room (all its days stay)
                if let onForecastShare, let today = cur.today, let plot = proxy.plotFrame,
                   let x = proxy.position(forX: today) {
                    let frame = geo[plot]
                    Capsule().fill(Theme.accent.opacity(0.75))
                        .frame(width: 4, height: 22)
                        .frame(width: 14, height: frame.height)
                        .contentShape(Rectangle())
                        .position(x: frame.minX + x, y: frame.midY)
                        #if os(macOS)
                        .onHover { inside in if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() } }
                        #endif
                        .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .local)
                            .onChanged { v in
                                let share = 1 - Double((v.location.x - frame.minX) / max(frame.width, 1))
                                liveShare = min(max(share, 0.1), 0.75)
                            }
                            .onEnded { _ in
                                if let liveShare { onForecastShare(liveShare) }
                                liveShare = nil
                            })
                        .help("Ziehen: Prognose schmaler oder breiter (alle Tage bleiben)")
                }
            }
        }
    }

    // MARK: bars

    @ViewBuilder private var barChart: some View {
        let bars = current.buckets
        let barUnit = resolvedBarUnit
        let unit = barUnit.calendarComponent
        let xLabel: LocalizedStringKey = switch barUnit {
        case .year: "Jahr"
        case .quarter: "Quartal"
        case .month: "Monat"
        case .day, .automatic: "Tag"
        }
        let lo = min(0, bars.map(\.euros).min() ?? 0)
        let hi = max(0, bars.map(\.euros).max() ?? 1)
        let pad = max((hi - lo) * 0.08, 1)
        // yearly bars: every gap is already a turn of the year
        let years = barUnit == .year ? []
            : bars.first.flatMap { f in bars.last.map { BalanceBuckets.yearStarts(from: f.start, to: $0.last) } } ?? []
        Chart {
            ForEach(bars) { b in
                BarMark(x: .value(xLabel, b.start, unit: unit), y: .value("Ø Saldo", b.euros),
                        width: .ratio(Self.barRatio))
                    .foregroundStyle(b.averageCents < 0 ? Theme.outflow : ink)
                    .cornerRadius(2.5)
            }
            // Plain date (no unit): the rule sits on the boundary between December and January.
            ForEach(years, id: \.self) { y in
                RuleMark(x: .value("Jahr", y))
                    .foregroundStyle(Theme.tertiary.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
            }
        }
        .chartYScale(domain: (lo - (lo < 0 ? pad : 0))...(hi + pad))
        .chartYAxis {
            yAxis(min: bars.map(\.euros).min() ?? 0, max: bars.map(\.euros).max() ?? 0,
                  domain: (lo - (lo < 0 ? pad : 0))...(hi + pad))
        }
        .chartXAxis { xAxis(span: xSpan, centered: barUnit != .day) }
        .chartOverlay { proxy in
            GeometryReader { geo in
                selectedBarMarker(in: bars, unit: barUnit, proxy: proxy, geo: geo)
                ObservationScope { barHighlight(in: bars, unit: barUnit, proxy: proxy, geo: geo) }
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let location):
                            guard let plot = proxy.plotFrame,
                                  let date: Date = proxy.value(atX: location.x - geo[plot].origin.x) else { return }
                            let hit = Self.bar(at: date, in: bars, unit: barUnit)
                            if hit != hover.bar { hover.bar = hit }
                        case .ended:
                            hover.bar = nil
                        }
                    }
                    .onTapGesture { location in
                        guard hasSelectionHandler, let plot = proxy.plotFrame,
                              let date: Date = proxy.value(atX: location.x - geo[plot].origin.x),
                              let hit = Self.bar(at: date, in: bars, unit: barUnit)
                        else { return }
                        emitSelection(start: hit.start, last: hit.last)
                    }
            }
        }
    }

    private func selectedBar(in bars: [BalanceBucket], unit: BalanceBarUnit) -> BalanceBucket? {
        guard let selectedDate, let date = DateText.date(selectedDate),
              let first = bars.first, let last = bars.last,
              date >= first.start, date <= last.last else { return nil }
        return Self.bar(at: date, in: bars, unit: unit)
    }

    /// Persistent outline marking the bar that contains `selectedDate`.
    @ViewBuilder private func selectedBarMarker(in bars: [BalanceBucket], unit: BalanceBarUnit,
                                                proxy: ChartProxy, geo: GeometryProxy) -> some View {
        if let b = selectedBar(in: bars, unit: unit), let plot = proxy.plotFrame,
           let x0 = proxy.position(forX: b.start),
           let x1 = unit.end(after: b.start).flatMap({ proxy.position(forX: $0) }) {
            let frame = geo[plot]
            let left = min(max(0, x0), frame.width)
            let right = min(max(left, x1), frame.width)
            RoundedRectangle(cornerRadius: 2.5)
                .strokeBorder(ink, lineWidth: 1.5)
                .background(RoundedRectangle(cornerRadius: 2.5).fill(ink.opacity(0.10)))
                .frame(width: max(4, right - left), height: frame.height)
                .offset(x: frame.minX + left, y: frame.minY)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .allowsHitTesting(false)
        }
    }

    /// The hovered bar, else the bar of the day at the top of the scrolled booking list (#593):
    /// a veil dims the plot beside it and the readout names it. Drawn in the overlay like the
    /// line chart's `marker`, so the marks never depend on it: Charts re-evaluates every mark
    /// whenever `body` runs, which is slow on long histories, and the scroll position changes
    /// many times a second.
    @ViewBuilder private func barHighlight(in bars: [BalanceBucket], unit: BalanceBarUnit,
                                           proxy: ChartProxy, geo: GeometryProxy) -> some View {
        if let b = hover.bar ?? followedBar(in: bars, unit: unit), let plot = proxy.plotFrame,
           let x0 = proxy.position(forX: b.start),
           let x1 = unit.end(after: b.start).flatMap({ proxy.position(forX: $0) }) {
            let frame = geo[plot]
            // In the colour the chart sits on, so only the bars fade and the plot stays invisible:
            // a bar at 0.85 under this shows at about 0.35 (white ones on a dark band at about 0.4).
            let veil = HeaderBand.chartSurface(tone: bandTone, hex: bandHex, style: surfaceStyle).opacity(0.59)
            let gapStart = min(max(0, x0), frame.width)
            ZStack(alignment: .topLeading) {
                HStack(spacing: 0) {
                    veil.frame(width: gapStart)
                    Color.clear.frame(width: max(0, min(x1, frame.width) - gapStart))
                    veil
                }
                .frame(width: frame.width, height: frame.height)
                .offset(x: frame.minX, y: frame.minY)
                if !showsReadoutAbovePlot {
                    PlotReadoutLayout(plot: frame, before: x0, after: x1, left: b.id * 2 > bars.count,
                                      constrainsWidth: usesLargerAxisLabels) {
                        readout(barTitle(b), prefix: "Ø ", cents: b.averageCents, plotWidth: frame.width)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .allowsHitTesting(false)
        }
    }

    /// Mac: the amount stands beside the chart (header, start page), the point only marks the day.
    private static var lowestColor: Color {
        #if os(macOS)
        Theme.accent
        #else
        Theme.warning
        #endif
    }
    /// Share of its day/month a bar takes: broad bars, small gaps.
    private static let barRatio = 0.84

    private func followedBar(in bars: [BalanceBucket], unit: BalanceBarUnit) -> BalanceBucket? {
        guard let day = model.scrollFocusDay, let date = DateText.date(day) else { return nil }
        return Self.bar(at: date, in: bars, unit: unit)
    }

    /// The bar containing `date`, else the one with the nearest start. Binary search over the
    /// date-ordered bars: the scroll position asks many times a second.
    static func bar(at date: Date, in bars: [BalanceBucket], unit: BalanceBarUnit) -> BalanceBucket? {
        var lo = 0, hi = bars.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if bars[mid].start <= date { lo = mid + 1 } else { hi = mid }
        }
        // bars[lo - 1] is the last bar starting on or before `date`
        if lo > 0, let end = unit.end(after: bars[lo - 1].start), date < end { return bars[lo - 1] }
        return bars[max(0, lo - 1)..<min(bars.count, lo + 1)]
            .min { abs($0.start.timeIntervalSince(date)) < abs($1.start.timeIntervalSince(date)) }
    }

    // MARK: shared

    /// Minimum, maximum and zero on the trailing axis (zero only if it lies in the shown
    /// range). Drop labels that are too close for the plot height and current text size.
    @AxisContentBuilder private func yAxis(min lo: Double, max hi: Double, domain: ClosedRange<Double>) -> some AxisContent {
        // two labels need at least their own height (plus air) between them; the x axis takes its share of the height
        let plot = chartHeight - 20 * axisLabelScale
        let labelGap = plot > 0 ? 18 * axisLabelScale / plot : 0.2
        let values = Self.axisValues(min: lo, max: hi, domain: domain, minGap: Swift.max(0.2, labelGap))
        AxisMarks(position: .trailing, values: values) { v in
            let isZero = v.as(Double.self) == 0
            AxisGridLine(stroke: StrokeStyle(lineWidth: isZero ? 0.75 : 0.5, dash: isZero ? [] : [2, 3]))
                .foregroundStyle(Theme.tertiary.opacity(isZero ? 0.7 : 0.45))
            AxisValueLabel {
                if let d = v.as(Double.self) {
                    // fixed minimum width: changing values never shift the plot sideways
                    Text(verbatim: Self.compactEuros(d, currency: currency))
                        .sensitive(.amounts)
                        .appFont(.caption2, monospacedDigit: true)
                        .foregroundStyle(BandText.tertiary)
                        .fixedSize()
                        .frame(minWidth: axisLabelWidth * textScale, alignment: .leading)
                }
            }
        }
    }

    /// Fits "-88.800 €" in Caption 2; longer labels (millions) widen it only then.
    /// ScaledMetric follows Dynamic Type (iOS), textScale the app setting (macOS).
    @ScaledMetric(relativeTo: .caption2) private var axisLabelWidth: CGFloat = 50
    @ScaledMetric(relativeTo: .caption2) private var dynamicAxisScale: CGFloat = 1
    @Environment(\.textScale) private var textScale

    private var axisLabelScale: CGFloat { usesLargerAxisLabels ? dynamicAxisScale : textScale }

    private var axisCollisionResolution: AxisValueLabelCollisionResolution {
        usesLargerAxisLabels ? .greedy : .automatic
    }

    private func labelStride(span: Double) -> Int {
        // X labels share the available width with the trailing currency axis.
        let width = usesLargerAxisLabels ? max(0, chartWidth.value - axisLabelWidth) : chartWidth.value
        return Self.xAxisStride(span: span, width: width, textScale: axisLabelScale)
    }

    /// Zero first (the reference), then max and min, each only if it keeps its distance.
    static func axisValues(min lo: Double, max hi: Double, domain: ClosedRange<Double>, minGap: Double = 0.2) -> [Double] {
        let gap = (domain.upperBound - domain.lowerBound) * minGap
        var out: [Double] = []
        for v in [0, hi, lo] where domain.contains(v) && out.allSatisfy({ abs($0 - v) >= gap }) {
            out.append(v)
        }
        return out
    }

    /// "4.820 €", "-850 €", "0 €", "1,2 Mio. €": three significant digits, short enough for the
    /// slim axis. German compact notation only abbreviates from millions on (and then drops
    /// the thousands separator below), so smaller amounts use the grouped number style.
    static func compactEuros(_ euros: Double, currency: String = "EUR") -> String {
        let digits = FloatingPointFormatStyle<Double>.number.precision(.significantDigits(1...3))
        // compact currency notation needs macOS 15; the compact number style is older
        let text = abs(euros) < 1_000_000 ? euros.formatted(digits) : euros.formatted(digits.notation(.compactName))
        return text + " " + Money.symbol(currency)
    }

    /// Every how many units (years, months, days) the x-axis gets a label: the smallest
    /// of `steps` for which all labels fit into `width` (each needs `labelWidth`).
    static func axisStride(units: Double, width: CGFloat, labelWidth: CGFloat, steps: [Int]) -> Int {
        let fit = max(Double(width / labelWidth), 1)
        return steps.first { units / Double($0) <= fit } ?? steps.last ?? 1
    }

    /// Label spacing of the x-axis over `span` days: years for long periods (every 1/2/5/10 so
    /// the labels never crowd), weekly days for short ones (this/last month), else months.
    static func xAxisStride(span: Double, width: CGFloat, textScale: CGFloat) -> Int {
        if span > 400 {
            axisStride(units: span / 365.25, width: width, labelWidth: 64 * textScale, steps: [1, 2, 5, 10, 20])
        } else if span < 62 {
            axisStride(units: span, width: width, labelWidth: 64 * textScale, steps: [7, 14, 28])
        } else {
            axisStride(units: span / 30.44, width: width, labelWidth: 44 * textScale, steps: [1, 2, 3, 6])
        }
    }

    /// `centered`: bar mode puts a year/month label under the middle of its bar, not its start.
    /// `until`: labels after it are left out (a squeezed forecast labels its months itself).
    @AxisContentBuilder private func xAxis(span: Double, centered: Bool = false, until: Date? = nil) -> some AxisContent {
        let count = Self.xAxisStride(span: span, width: chartWidth.value, textScale: textScale)
        if span > 400 {
            AxisMarks(values: .stride(by: .year, count: count)) { v in
                // centred = midway to the next label: only right if that is the next year
                AxisValueLabel(centered: centered && count == 1, collisionResolution: axisCollisionResolution) {
                    Self.axisDate(v, .dateTime.year())
                }
                    .foregroundStyle(BandText.tertiary)
            }
        } else if span < 62 {
            AxisMarks(values: .stride(by: .day, count: count)) { v in
                AxisValueLabel {
                    if let until, let d = v.as(Date.self), d > until { EmptyView() } else { Self.axisDate(v, .dateTime.day().month(.abbreviated)) }
                }
                    .foregroundStyle(BandText.tertiary)
            }
        } else {
            AxisMarks(values: .stride(by: .month, count: count)) { v in
                AxisValueLabel(centered: centered && count == 1) {
                    if let until, let d = v.as(Date.self), d > until { EmptyView() } else { Self.axisDate(v, .dateTime.month(.abbreviated)) }
                }
                    .foregroundStyle(BandText.tertiary)
            }
        }
    }

    /// `AxisValueLabel(format:)` keeps the system size; this follows the text size setting.
    private static func axisDate(_ value: AxisValue, _ format: Date.FormatStyle) -> some View {
        Text(verbatim: value.as(Date.self)?.formatted(format) ?? "").appFont(.caption2).fixedSize()
    }

    private func readout(_ title: String, prefix: String = "", cents: Int64, plotWidth: CGFloat? = nil) -> some View {
        VStack(spacing: 1) {
            Text(title)
                .appFont(.caption2)
                .foregroundStyle(BandText.secondary)
                .fixedSize(horizontal: false, vertical: usesLargerAxisLabels)
            Text(verbatim: prefix + Money.format(cents, currency: currency))
                .sensitive(.amounts)
                .appFont(.caption, weight: .semibold, monospacedDigit: true)
                .foregroundStyle(cents < 0 ? Theme.outflow : Theme.text)
                .fixedSize(horizontal: false, vertical: usesLargerAxisLabels)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .frame(maxWidth: usesLargerAxisLabels ? plotWidth : nil)
        .fixedSize(horizontal: false, vertical: usesLargerAxisLabels)
        // A flat, unbordered plate keeps the readout legible over the chart
        // without turning it into another card.
        .background(onBand ? Theme.bandBarHover : Theme.systemSurface)
        .clipped()
    }
}

/// Places a chart readout at the top of `plot`, 4 pt before (`left`) or after the marked x range
/// (plot coordinates), and keeps it inside the plot like an annotation's `.fit(to: .chart)`.
private struct PlotReadoutLayout: Layout {
    let plot: CGRect
    let before: CGFloat
    let after: CGFloat
    let left: Bool
    let constrainsWidth: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let readout = subviews.first else { return }
        let idealWidth = readout.sizeThatFits(.unspecified).width
        let width = constrainsWidth ? min(idealWidth, plot.width) : idealWidth
        let x = min(max(left ? before - 4 - width : after + 4, 0), max(0, plot.width - width))
        // Use the chosen width for both measurement and placement so wrapped
        // lines get their full height, even when the ideal width is too large.
        let position = CGPoint(x: bounds.minX + plot.minX + x, y: bounds.minY + plot.minY)
        if constrainsWidth {
            let height = readout.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
            readout.place(at: position, proposal: ProposedViewSize(width: width, height: height))
        } else {
            readout.place(at: position, proposal: .unspecified)
        }
    }
}

/// The parts of `BalanceChart` that follow the hover: the accessibility value and the day the
/// booking list highlights (#593). A modifier of its own, so only it re-runs on a hover step.
private struct HoverObservers: ViewModifier {
    @Environment(AppModel.self) private var model
    let hover: BalanceChart.Hover
    let value: () -> String

    func body(content: Content) -> some View {
        content
            .accessibilityValue(value())
            .onChange(of: hover.point) { _, h in model.chartHoverDay = h.map { DateText.iso($0.date) } }
            .onChange(of: hover.bar) { _, b in model.chartHoverDay = b.map { DateText.iso($0.last) } }
    }
}

/// Builds `content` in a body of its own: observable state it reads invalidates this view,
/// not the one that made the closure.
private struct ObservationScope<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View { content() }
}

/// Audio Graph / VoiceOver chart description of the balance history.
private struct BalanceChartDescriptor: AXChartDescriptorRepresentable {
    let points: [(Date, Double)]
    var currency = "EUR"

    func makeChartDescriptor() -> AXChartDescriptor {
        let dates = points.map(\.0)
        let values = points.map(\.1)
        let lo = dates.first?.timeIntervalSince1970 ?? 0
        let hi = dates.last?.timeIntervalSince1970 ?? 1
        let x = AXNumericDataAxisDescriptor(
            title: String(localized: "Datum"), range: lo...max(hi, lo + 1), gridlinePositions: []
        ) { Date(timeIntervalSince1970: $0).formatted(date: .abbreviated, time: .omitted) }
        let y = AXNumericDataAxisDescriptor(
            title: String(localized: "Saldo"), range: (values.min() ?? 0)...max(values.max() ?? 1, (values.min() ?? 0) + 1), gridlinePositions: []
        ) { Money.format(Int64(($0 * 100).rounded()), currency: currency) }
        let series = AXDataSeriesDescriptor(
            name: String(localized: "Saldo"), isContinuous: true,
            dataPoints: points.map { AXDataPoint(x: $0.0.timeIntervalSince1970, y: $0.1) }
        )
        return AXChartDescriptor(title: String(localized: "Saldoverlauf"), summary: nil, xAxis: x, yAxis: y, additionalAxes: [], series: [series])
    }
}

/// Value series of a securities depot (#465): the daily walk-back carries today's value
/// flat across the whole period, so the line is cut to the real value dates: nothing
/// before the first change and nothing after the last snapshot (`lastDate`).
///
/// Interim: the cut follows the first and last *change* of the value. That is a heuristic of the
/// booking walk back, not an interface: several real valuations may share one value. A real
/// valuation history (one point per valuation day) should hand over its first and last day instead,
/// and this cut goes away.
enum DepotChartSeries {
    static func points(_ all: [DailyBalance], lastDate: String) -> [DailyBalance] {
        var pts = lastDate.isEmpty ? all : all.filter { $0.date <= lastDate }
        guard let firstChange = pts.indices.dropFirst().first(where: { pts[$0].balanceCents != pts[$0 - 1].balanceCents }) else {
            return []   // never changed: a single value, not a line
        }
        pts = Array(pts[(firstChange - 1)...])
        // drop a flat tail after the last change (not carried forward to today)
        if let lastChange = pts.indices.dropFirst().last(where: { pts[$0].balanceCents != pts[$0 - 1].balanceCents }) {
            pts = Array(pts[...lastChange])
        }
        return pts
    }
}

/// Popover of the amount filter (#357): from / to as absolute amounts, empty = open.
struct AmountFilterForm: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.effectiveReduceTransparency) private var reduceTransparency
    @Binding var isPresented: Bool
    @State private var minText = ""
    @State private var maxText = ""

    /// Empty = no limit; nil = not a valid, non-negative amount.
    private static func cents(_ text: String) -> Int64?? {
        let t = text.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { return .some(nil) }
        guard let c = Money.parseCents(t), c >= 0 else { return nil }
        return .some(c)
    }

    private var parsed: AmountFilter? {
        guard let lo = Self.cents(minText), let hi = Self.cents(maxText) else { return nil }
        return AmountFilter(minCents: lo, maxCents: hi).normalized
    }

    private func apply() {
        guard let filter = parsed else { return }
        model.interactiveAmountFilter = filter
        isPresented = false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    Text("Von")
                    field("Von", prompt: "Kein Minimum", text: $minText)
                }
                GridRow {
                    Text("Bis")
                    field("Bis", prompt: "Kein Maximum", text: $maxText)
                }
            }
            Text("Betrag ohne Vorzeichen.")
                .appFont(.caption)
                .foregroundStyle(BandText.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Zurücksetzen") {
                    minText = ""; maxText = ""
                    model.interactiveAmountFilter = AmountFilter()
                    isPresented = false
                }
                .disabled(!model.amountFilter.isActive && minText.isEmpty && maxText.isEmpty)
                Spacer()
                Button("Abbrechen", role: .cancel) { isPresented = false }
                    .keyboardShortcut(.cancelAction)
                Button("Übernehmen") { apply() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(parsed == nil)
            }
        }
        // Like the rows of the account menu next to it: body size in the primary text colour.
        .appFont(.body)
        .foregroundStyle(Theme.text)
        .padding(16)
        .frame(minWidth: 300)
        // The popover's own fill is darker than the account menu's panel: lift it to that translucent
        // grey-blue in dark mode (a thin material under a light tint).
        .background {
            if colorScheme == .dark {
                ZStack {
                    if reduceTransparency { Theme.card } else { Rectangle().fill(.ultraThinMaterial) }
                    Color(red: 0.62, green: 0.70, blue: 0.92).opacity(0.16) // the menu's blue-grey
                }
            }
        }
        #if os(iOS)
        .presentationDetents([.medium])
        #endif
        .onAppear {
            let f = model.amountFilter
            minText = f.minCents.map(Money.plain) ?? ""
            maxText = f.maxCents.map(Money.plain) ?? ""
        }
    }

    private func field(_ title: LocalizedStringKey, prompt: LocalizedStringKey, text: Binding<String>) -> some View {
        HStack(spacing: 4) {
            TextField(title, text: text, prompt: Text(prompt))
                .labelsHidden()
                // a framed field: the plain one was hard to tell from the popover's fill
                .textFieldStyle(.roundedBorder)
                .appFont(.body, monospacedDigit: true)
                .multilineTextAlignment(.trailing)
                .frame(width: 125)
                .onSubmit { apply() }
            Text(verbatim: Money.symbol(model.balanceCurrency)).fixedSize()
        }
        .fixedSize()
    }
}

#if os(macOS)
/// The header chart's controls in the toolbar (shown, line, bars, pie; bar width), next to the tabs.
struct ChartToolbarControl: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        // list or table; the chart's own controls sit below the chart
        BookingListStylePicker()
        .fixedSize()
        .disabled(model.mainPage != .list || model.presentation != .bookings)
    }
}
#endif

/// „Prognose“ of the header chart: the expected balance as a dashed line with a band, its reach,
/// and what it is built from.
struct ForecastToggle: View {
    @AppStorage(ForecastData.headerKey) private var showForecast = true
    @AppStorage(ForecastData.horizonKey) private var days = ForecastData.horizon
    /// The everyday spending per day of the last load, for the explanation in the menu.
    @MainActor static var lastDaily: Int64 = 0

    var body: some View {
        Toggle("Prognose anzeigen", isOn: $showForecast)
        Picker("Reichweite", selection: $days) {
            ForEach(ForecastData.horizons, id: \.self) { Text("\($0) Tage").tag($0) }
        }
        .disabled(!showForecast)
        Text("Feste Zahlungen plus Alltagsausgaben Ø \(Money.format(abs(Self.lastDaily))) pro Tag (letzte 90 Tage)")
            .sensitive(.amounts)
    }
}

/// Below the balance chart: what it shows (forecast, its band, the lowest day, the reach) and,
/// once the forecast was squeezed, the way back to its true width.
struct ChartShowOptions: View {
    @AppStorage(ForecastData.headerKey) private var showForecast = true
    @AppStorage(ForecastData.bandKey) private var showBand = true
    @AppStorage(ForecastData.lowestKey) private var showLowest = true
    @AppStorage(ForecastData.horizonKey) private var days = ForecastData.horizon
    @AppStorage(ForecastData.shareKey) private var share = 0.0

    var body: some View {
        HStack(spacing: 6) {
            Text("Anzeigen:").foregroundStyle(Theme.tertiary)
            chip(String(localized: "Prognose"), $showForecast)
            if showForecast {
                chip(String(localized: "Spanne"), $showBand)
                chip(String(localized: "Tiefster Stand"), $showLowest)
                Menu {
                    Picker("Reichweite", selection: $days) {
                        ForEach(ForecastData.horizons, id: \.self) { Text("\($0) Tage").tag($0) }
                    }
                    .pickerStyle(.inline)
                } label: {
                    Text("\(days) Tage").foregroundStyle(Theme.secondary)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Reichweite der Prognose")
                if share > 0 {
                    Button("Breite zurücksetzen") { share = 0 }.macLinkButton()
                }
            }
            Spacer(minLength: 0)
        }
        .appFont(.caption)
    }

    private func chip(_ title: String, _ on: Binding<Bool>) -> some View {
        Button { on.wrappedValue.toggle() } label: {
            HStack(spacing: 4) {
                Image(systemName: on.wrappedValue ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 10))
                    .foregroundStyle(on.wrappedValue ? Theme.accent : Theme.tertiary)
                Text(title).foregroundStyle(on.wrappedValue ? Theme.text : Theme.secondary)
            }
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(on.wrappedValue ? Theme.accent.opacity(0.1) : Color.clear))
            .overlay(Capsule().strokeBorder(Theme.border))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on.wrappedValue ? .isSelected : [])
    }
}

/// „Gesamt aller Konten …“ below „Verfügbar“ in the header of „Alle Konten“ (#2560): the sidebar's total.
struct OverallTotalLine: View {
    let cents: Int64
    let currency: String
    let stacked: Bool

    var body: some View {
        Text("Gesamt aller Konten \(Money.format(cents, currency: currency))")
            .sensitive(.amounts)
            .appFont(.caption, monospacedDigit: true)
            .foregroundStyle(BandText.secondary)
            .lineLimit(stacked ? nil : 1)
            .fixedSize(horizontal: false, vertical: stacked)
            .help("Summe aller Konten, die in die Gesamtsumme zählen – auch Festgeld, Bausparen, Depots und Kredite, wie „Alle Konten“ in der Seitenleiste. Nur die Hauptwährung: Konten in anderen Währungen sind nicht enthalten.")
    }
}
