import SwiftUI
import Charts
import GiroCrabCore

/// The table of the Haushaltsbuch: every item by month, in sections that fold, and the check against the bank.
struct MonthMatrixView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.textScale) private var scale
    @AppStorage(MonthMatrixView.openKey) private var openRows = MonthMatrixView.standardOpen
    let data: MonthData
    let matrix: MonthMatrix
    let person: String?
    let palette: BookPalette
    let checks: [AccountCheck]
    let changed: () -> Void
    @State private var picked: Cell?

    static let openKey = "analysis.book.open"
    static let standardOpen = "income\nfixed\nflexible"
    private static let checkID = "check"

    private struct Cell: Equatable { let row: String; let month: Int }

    private var opened: Set<String> { Set(openRows.split(separator: "\n").map(String.init)) }
    private var hasBudget: Bool { matrix.hasBudget }
    private var width: CGFloat { (hasBudget ? 1000 : 940) * scale }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ViewThatFits(in: .horizontal) {
                table
                ScrollView(.horizontal) { table.frame(width: width) }
            }
            notes
        }
    }

    private var foldable: [String] {
        matrix.rows.flatMap { s in [s.id] + s.children.filter { !$0.children.isEmpty }.map(\.id) }
    }

    private func toggle(_ id: String) {
        var now = opened
        if now.remove(id) == nil { now.insert(id) }
        openRows = now.sorted().joined(separator: "\n")
    }

    // MARK: - Table

    /// The rows on screen: closed ones keep their sum, their parts are left out.
    static func visible(_ matrix: MonthMatrix) -> [MonthMatrix.Row] {
        let opened = Set((AppDefaults.store.string(forKey: openKey) ?? standardOpen).split(separator: "\n").map(String.init))
        func walk(_ row: MonthMatrix.Row) -> [MonthMatrix.Row] {
            [row] + (opened.contains(row.id) ? row.children.flatMap(walk) : [])
        }
        return matrix.rows.flatMap(walk)
    }

    private var table: some View {
        let all = foldable, isOpen = all.allSatisfy(opened.contains), elapsed = Int64(matrix.elapsed)
        return VStack(spacing: 0) {
            line(name: Text("in ganzen Euro"), months: Self.monthNames.map { Text(verbatim: $0) },
                 total: Text("Summe"), average: Text(verbatim: "Ø"), budget: Text("Budget"))
                .appFont(.caption, weight: .semibold).foregroundStyle(Theme.secondary).padding(.vertical, 5)
                .overlay(alignment: .leading) {
                    Button(isOpen ? "Alles einrollen" : "Alles ausrollen", systemImage: isOpen ? "chevron.up.2" : "chevron.down.2") {
                        openRows = (isOpen ? [] : all).joined(separator: "\n")
                    }
                    .labelStyle(.iconOnly).buttonStyle(.plain).appFont(.caption2, weight: .semibold).foregroundStyle(Theme.tertiary)
                    .padding(.leading, 7).help(isOpen ? "Alles einrollen" : "Alles ausrollen")
                }
            Divider()
            ForEach(Self.visible(matrix)) { row in
                rowView(row, elapsed: matrix.elapsed)
                Divider()
            }
            let left = matrix.left, sum = left.reduce(0, +)
            line(name: Text("Übrig"), months: left.map { Text(verbatim: Self.euro($0)) },
                 total: Text(verbatim: Self.euro(sum)), average: Text(verbatim: Self.euro(sum / elapsed)).foregroundStyle(Theme.secondary), budget: Text(verbatim: ""))
                .sensitive(.amounts)
                .appFont(.callout, weight: .semibold, monospacedDigit: true).padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 7).fill(Theme.accent.opacity(0.12)))
                .padding(.vertical, 8)
            if !checks.isEmpty { checkRows(BookCheck(checks, left: left)) }
        }
        .background(alignment: .trailing) {
            // between the months and their sum
            Rectangle().fill(Theme.border).frame(width: 1).padding(.trailing, 8 + (hasBudget ? 180 : 120) * scale - 7)
        }
        .frame(minWidth: width, maxWidth: .infinity)
    }

    // MARK: - Check against the bank

    @ViewBuilder private func checkRows(_ check: BookCheck) -> some View {
        let isOpen = opened.contains(Self.checkID)
        HStack(spacing: 0) {
            Button { toggle(Self.checkID) } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right").appFont(.caption2, weight: .semibold).foregroundStyle(Theme.tertiary)
                        .rotationEffect(.degrees(isOpen ? 90 : 0)).frame(width: 10)
                    Text("Kontoabgleich")
                }
                .padding(.leading, 8).frame(minWidth: 170 * scale, maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            ForEach(0..<12, id: \.self) { m in
                let cell = Cell(row: Self.checkID, month: m)
                Button { picked = cell } label: {
                    checkMark(check.state[m], check.difference[m]).frame(width: 54 * scale, alignment: .trailing).contentShape(Rectangle())
                }
                .buttonStyle(.plain).disabled(check.bank[m] == nil)
                .overlay {
                    if picked == cell {
                        CellPopover(close: { picked = nil }) { done in
                            CheckDetails(year: matrix.year, month: m, checks: checks, state: check.state[m], difference: check.difference[m], changed: { done(); changed() }, close: done)
                        }
                    }
                }
            }
            Color.clear.frame(width: (hasBudget ? 180 : 120) * scale, height: 1)
        }
        .padding(.trailing, 8)
        .appFont(.callout, weight: .semibold, monospacedDigit: true).padding(.vertical, 7)
        .background(Theme.secondary.opacity(0.07))
        Divider()
        if isOpen {
            let left = matrix.left
            checkLine("Stand am Anfang", check.start)
            checkLine("+ Übrig", left.indices.map { check.bank[$0] == nil ? nil : left[$0] }, sums: true)
            checkLine("± Umbuchungen", check.others.indices.map { check.bank[$0] == nil ? nil : check.others[$0] }, sums: true)
            checkLine("= müsste da sein", check.expected)
            checkLine("Stand laut Bank", check.bank)
            checkLine("Unterschied", check.difference.indices.map { check.state[$0] == .unknown ? nil : check.difference[$0] },
                      marked: Set(check.state.indices.filter { check.state[$0] == .differs }))
        }
    }

    @ViewBuilder private func checkMark(_ state: BookCheck.State, _ cents: Int64) -> some View {
        switch state {
        case .fits: Image(systemName: "checkmark").appFont(.caption, weight: .semibold).foregroundStyle(Theme.inflow).accessibilityLabel(Text("stimmt"))
        case .accepted: Image(systemName: "checkmark").appFont(.caption, weight: .semibold).foregroundStyle(Theme.tertiary).accessibilityLabel(Text("passt so"))
        case .unknown: Text(verbatim: "·").foregroundStyle(Theme.tertiary).accessibilityLabel(Text("noch kein Stand der Bank"))
        case .differs:
            // less than half a euro must not read as "–"
            Text(verbatim: Self.gap(cents)).foregroundStyle(Theme.warning).sensitive(.amounts).background(alignment: .trailing) { mark }
        }
    }

    static func gap(_ cents: Int64) -> String { abs(cents) < 100 ? Money.format(abs(cents)) : euro(abs(cents)) + " €" }

    private var mark: some View {
        RoundedRectangle(cornerRadius: 5).fill(Theme.warning.opacity(0.16)).frame(width: 50 * scale).padding(.vertical, -2).padding(.trailing, -4)
    }

    @ViewBuilder private func checkLine(_ name: LocalizedStringKey, _ values: [Int64?], sums: Bool = false, marked: Set<Int> = []) -> some View {
        let sum = values.reduce(Int64(0)) { $0 + ($1 ?? 0) }
        HStack(spacing: 0) {
            Text(name).lineLimit(1).padding(.leading, 39).frame(minWidth: 170 * scale, maxWidth: .infinity, alignment: .leading)
            ForEach(values.indices, id: \.self) { m in
                Text(verbatim: values[m].map(Self.euro) ?? "").foregroundStyle(marked.contains(m) ? Theme.warning : Theme.text)
                    .frame(width: 54 * scale, alignment: .trailing).background(alignment: .trailing) { if marked.contains(m) { mark } }
            }
            Text(verbatim: sums ? Self.euro(sum) : "").fontWeight(.semibold).frame(width: 64 * scale, alignment: .trailing)
            Text(verbatim: sums ? Self.euro(sum / Int64(matrix.elapsed)) : "").foregroundStyle(Theme.secondary).frame(width: 56 * scale, alignment: .trailing)
            if hasBudget { Color.clear.frame(width: 60 * scale, height: 1) }
        }
        .sensitive(.amounts)
        .padding(.trailing, 8).appFont(.callout, monospacedDigit: true).padding(.vertical, 5)
        Divider()
    }

    private func line(name: Text, months: [Text], total: Text, average: Text, budget: Text) -> some View {
        HStack(spacing: 0) {
            name.padding(.leading, 24).frame(minWidth: 170 * scale, maxWidth: .infinity, alignment: .leading)
            ForEach(months.indices, id: \.self) { months[$0].frame(width: 54 * scale, alignment: .trailing) }
            total.frame(width: 64 * scale, alignment: .trailing)
            average.frame(width: 56 * scale, alignment: .trailing)
            if hasBudget { budget.frame(width: 60 * scale, alignment: .trailing) }
        }
        .padding(.trailing, 8)
    }

    private func rowView(_ row: MonthMatrix.Row, elapsed: Int) -> some View {
        let outliers = row.outliers
        let over = row.budget.map { row.total > $0 } ?? false
        return HStack(spacing: 0) {
            Button { if !row.children.isEmpty { toggle(row.id) } } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right").appFont(.caption2, weight: .semibold).foregroundStyle(Theme.tertiary)
                        .rotationEffect(.degrees(opened.contains(row.id) ? 90 : 0)).frame(width: 10)
                        .opacity(row.children.isEmpty ? 0 : 1)
                    if row.level == 1 {
                        RoundedRectangle(cornerRadius: 3).fill(palette.color(row)).frame(width: 10, height: 10)
                    }
                    Text(row.name).lineLimit(1).sensitive(row.isPerson ? .personal : .labels)
                }
                .padding(.leading, 8 + CGFloat(row.level) * 15 + (row.level == 2 ? 16 : 0))
                .frame(minWidth: 170 * scale, maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .contextMenu { costMenu(row) }
            ForEach(0..<12, id: \.self) { m in
                let cell = Cell(row: row.id, month: m)
                Button { picked = cell } label: {
                    Text(verbatim: Self.euro(row.months[m])).sensitive(.amounts)
                        .foregroundStyle(outliers.contains(m) ? Theme.warning : tint(row))
                        .frame(width: 54 * scale, alignment: .trailing)
                        .background(alignment: .trailing) { if outliers.contains(m) { mark } }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).disabled(row.months[m] == 0)
                .overlay { if picked == cell { CellPopover(close: { picked = nil }) { _ in CellBookings(title: row.name, entries: entries(row, month: m)) } } }
            }
            Text(verbatim: Self.euro(row.total)).fontWeight(.semibold).frame(width: 64 * scale, alignment: .trailing).sensitive(.amounts)
            Text(verbatim: Self.euro(row.total / Int64(elapsed))).foregroundStyle(Theme.secondary)
                .frame(width: 56 * scale, alignment: .trailing).sensitive(.amounts)
            if hasBudget {
                Text(verbatim: row.budget.map(Self.euro) ?? "").foregroundStyle(over ? Theme.warning : Theme.secondary)
                    .frame(width: 60 * scale, alignment: .trailing).sensitive(.amounts)
            }
        }
        .padding(.trailing, 8)
        .foregroundStyle(tint(row))
        .appFont(.callout, weight: row.level == 0 ? .semibold : .regular, monospacedDigit: true)
        .padding(.vertical, row.level == 0 ? 7 : 5)
        .background(row.level == 0 ? Theme.secondary.opacity(0.07) : .clear)
    }

    private func tint(_ row: MonthMatrix.Row) -> Color {
        row.level == 2 ? Theme.secondary : row.section == .income && row.level == 0 ? Theme.inflow : Theme.text
    }

    @ViewBuilder private func costMenu(_ row: MonthMatrix.Row) -> some View {
        if let id = row.categoryID, row.section.isCost {
            Button("Zu den Fixkosten") { move(id, true) }.disabled(row.section == .fixed)
            Button("Zu den flexiblen Kosten") { move(id, false) }.disabled(row.section == .flexible)
            if data.overrides[id] != nil { Button("Automatisch zuordnen") { move(id, nil) } }
        }
    }

    private func move(_ id: Int64, _ fixed: Bool?) {
        Task { await model.setCostKind(fixed, category: id); changed() }
    }

    private func entries(_ row: MonthMatrix.Row, month: Int) -> [MonthMatrix.Entry] {
        let parts = row.id.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        return data.entries.filter { e in
            e.month == month && (person == nil || e.person.key == person) && e.section.rawValue == parts[0]
                && (parts.count < 2 || e.groupKey == parts[1]) && (parts.count < 3 || e.itemKey == parts[2])
        }
    }

    // MARK: - Below the table

    @ViewBuilder private var notes: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Orange: flexible Kosten, die deutlich höher waren als in einem üblichen Monat. Fix oder flexibel änderst du per Rechtsklick auf die Kategorie.")
            if !checks.isEmpty {
                Text("Kontoabgleich: Geld aufs Sparkonto steht nur dort, weil es keine Ausgabe ist. GiroCrab merkt sich jeden Monat den Stand der Bank. Für frühere Monate klickst du auf den Punkt und trägst ihn aus dem Kontoauszug ein.")
            }
            if !data.otherCurrencies.isEmpty {
                Text("Nicht enthalten: Buchungen in \(data.otherCurrencies.joined(separator: ", "))")
            }
        }
        .appFont(.caption).foregroundStyle(Theme.secondary)
    }

    // MARK: - Helpers

    /// "2026-07-05" → "05.07."
    static func day(_ iso: String) -> String { iso.count < 10 ? iso : "\(iso.dropFirst(8).prefix(2)).\(iso.dropFirst(5).prefix(2))." }

    static let monthNames = Calendar.current.shortStandaloneMonthSymbols

    /// Whole euros, so twelve months fit side by side; a click shows the cents.
    static func euro(_ cents: Int64) -> String {
        let value = (Double(cents) / 100).rounded()
        return value == 0 ? "–" : value.formatted(.number.precision(.fractionLength(0))).replacingOccurrences(of: "-", with: "−")
    }
}

/// A popover over a cell of the table.
private struct CellPopover<Content: View>: View {
    let close: () -> Void
    @ViewBuilder let content: (_ done: @escaping () -> Void) -> Content
    @State private var shows = false

    var body: some View {
        Color.clear.allowsHitTesting(false)
            .onAppear { shows = true }
            .onChange(of: shows) { _, now in if !now { close() } }
            .capturablePopover(isPresented: $shows, arrowEdge: .bottom) { content { shows = false } }
    }
}

/// The bookings behind an amount.
private struct CellBookings: View {
    let title: String
    let entries: [MonthMatrix.Entry]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).appFont(.callout, weight: .semibold).sensitive()
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(Array(entries.sorted { $0.date < $1.date }.enumerated()), id: \.offset) { _, e in
                        HStack(spacing: 10) {
                            Text(verbatim: MonthMatrixView.day(e.date)).foregroundStyle(Theme.secondary)
                            Text(e.payee).lineLimit(1).sensitive()
                            Spacer(minLength: 12)
                            Text(Money.format(e.cents)).fixedSize().sensitive(.amounts)
                        }
                        .appFont(.callout, monospacedDigit: true)
                    }
                }
            }
            .frame(maxHeight: 260).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14).frame(width: 340)
    }
}

/// One month of the Kontoabgleich: what is wrong, the balances of the bank, and what to do.
struct CheckDetails: View {
    @Environment(AppModel.self) private var model
    let year: Int
    /// 0 = January.
    let month: Int
    let checks: [AccountCheck]
    let state: BookCheck.State
    let difference: Int64
    let changed: () -> Void
    let close: () -> Void
    /// What was typed: account and month → amount.
    @State private var typed: [String: String] = [:]

    private var key: String { String(format: "%04d-%02d", year, month + 1) }
    private var before: String { month == 0 ? "\(year - 1)-12" : String(format: "%04d-%02d", year, month) }
    private var name: String { Calendar.current.standaloneMonthSymbols[month] }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).appFont(.callout, weight: .semibold).sensitive(.amounts)
            Text(text).appFont(.callout).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
            ForEach(checks, id: \.account) { c in
                let a = model.allAccounts.first { $0.id == c.account }
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(a?.name ?? "").fontWeight(.medium).lineLimit(1).sensitive(.personal)
                        Spacer()
                        if let d = c.difference[month], d != 0 {
                            Text(verbatim: Money.format(d)).foregroundStyle(c.accepted.contains(month) ? Theme.secondary : Theme.warning).sensitive(.amounts)
                        }
                    }
                    if !c.noted.contains(where: { $0 < key }) { field("Stand am Monatsanfang", c.account, before) }
                    field("Stand am Monatsende", c.account, key, known: c.noted.contains(key) ? c.bank[month + 1] : nil)
                }
                .appFont(.callout, monospacedDigit: true).padding(.top, 4)
            }
            HStack(spacing: 8) {
                if !typed.values.allSatisfy(\.isEmpty) {
                    Button("Übernehmen", action: save).keyboardShortcut(.defaultAction).disabled(amounts == nil)
                }
                if let first = checks.first(where: { ($0.difference[month] ?? 0) != 0 }) ?? checks.first {
                    Button("Buchungen im \(name)") {
                        close()
                        model.mainPage = .list
                        model.selectFromSidebar(.account(first.account))
                        model.period = .month(year, month + 1)
                    }
                }
                if state == .differs { Button("Passt so", action: accept) }
            }
            .padding(.top, 4)
        }
        .padding(16).frame(width: 360)
    }

    private var title: String {
        switch state {
        case .fits: String(localized: "\(name): stimmt")
        case .accepted: String(localized: "\(name): passt so")
        case .unknown: String(localized: "\(name): noch nicht geprüft")
        case .differs: String(localized: "\(name): \(MonthMatrixView.gap(difference)) Unterschied")
        }
    }

    private var text: LocalizedStringKey {
        switch state {
        case .fits: "Der Stand der Bank passt zu den Buchungen."
        case .accepted: "Es gibt einen Unterschied, den du geprüft hast."
        case .unknown: "Trage die Stände aus dem Kontoauszug ein, dann prüft GiroCrab den Monat."
        case .differs: difference < 0 ? "Laut Bank ist weniger auf dem Konto, als die Buchungen ergeben. Wahrscheinlich fehlt eine Buchung."
            : "Laut Bank ist mehr auf dem Konto, als die Buchungen ergeben. Wahrscheinlich fehlt ein Eingang, oder eine Buchung ist doppelt."
        }
    }

    private func field(_ title: LocalizedStringKey, _ account: Int64, _ month: String, known: Int64? = nil) -> some View {
        let id = "\(account)/\(month)"
        return HStack {
            Text(title).foregroundStyle(Theme.secondary)
            Spacer()
            TextField(known.map { Money.format($0) } ?? String(localized: "Betrag"), text: Binding(get: { typed[id] ?? "" }, set: { typed[id] = $0 }))
                .textFieldStyle(.roundedBorder).multilineTextAlignment(.trailing).frame(width: 120).sensitive(.amounts)
                .accessibilityLabel(Text(title))
        }
    }

    /// nil while something typed is no amount.
    private var amounts: [(account: Int64, month: String, cents: Int64)]? {
        var out: [(Int64, String, Int64)] = []
        for (id, text) in typed where !text.trimmingCharacters(in: .whitespaces).isEmpty {
            let parts = id.split(separator: "/").map(String.init)
            guard let account = Int64(parts[0]), let cents = Money.parseCents(text) else { return nil }
            out.append((account, parts[1], cents))
        }
        return out
    }

    private func save() {
        guard let amounts else { return }
        let today = DateText.iso(Date())
        Task {
            await model.changeBankBook { book in
                for a in amounts { book.note(.init(date: min(AccountCheck.lastDay(a.month), today), cents: a.cents), account: a.account) }
            }
            changed()
        }
    }

    private func accept() {
        let month = month, key = key, checks = checks
        Task {
            await model.changeBankBook { book in
                for c in checks { if let d = c.difference[month], d != 0 { book.accepted["\(c.account)", default: [:]][key] = d } }
            }
            changed()
        }
    }
}

/// The Haushaltsbuch on one A4 page across; many rows get smaller instead of a second page.
struct MonthPrintPage: View {
    let matrix: MonthMatrix
    let rows: [MonthMatrix.Row]
    let person: String?
    let palette: BookPalette

    static let size = CGSize(width: 842, height: 595)

    private var height: CGFloat { min(17, 480 / CGFloat(rows.count + 2)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: String(localized: "Haushaltsbuch \(String(matrix.year))") + (person.map { " · " + $0 } ?? "")).font(.system(size: 18, weight: .bold))
            Text("in ganzen Euro").font(.system(size: 9)).foregroundStyle(.secondary).padding(.bottom, 8)
            line("", MonthMatrixView.monthNames, String(localized: "Summe"), "Ø", String(localized: "Budget"), bold: true)
            ForEach(rows) { r in
                line(r.name, r.months.map(MonthMatrixView.euro), MonthMatrixView.euro(r.total), MonthMatrixView.euro(r.total / Int64(matrix.elapsed)),
                     r.budget.map(MonthMatrixView.euro) ?? "", bold: r.level == 0, level: r.level, dot: r.level == 1 ? palette.color(r) : nil)
                    .background(Color.gray.opacity(r.level == 0 ? 0.15 : 0))
            }
            let left = matrix.left, sum = left.reduce(0, +)
            line(String(localized: "Übrig"), left.map(MonthMatrixView.euro), MonthMatrixView.euro(sum), MonthMatrixView.euro(sum / Int64(matrix.elapsed)), "", bold: true)
                .background(Color.blue.opacity(0.12))
            Spacer(minLength: 0)
        }
        .foregroundStyle(.black).padding(32)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading).background(.white)
    }

    private func line(_ name: String, _ months: [String], _ total: String, _ average: String, _ budget: String, bold: Bool, level: Int = 0, dot: Color? = nil) -> some View {
        HStack(spacing: 0) {
            HStack(spacing: 4) {
                if let dot { RoundedRectangle(cornerRadius: 1.5).fill(dot).frame(width: 6, height: 6) }
                Text(name).lineLimit(1)
            }
            .padding(.leading, 4 + CGFloat(level) * 9 + (level == 2 ? 10 : 0)).frame(maxWidth: .infinity, alignment: .leading)
            ForEach(months.indices, id: \.self) { Text(months[$0]).frame(width: 40, alignment: .trailing) }
            Text(total).bold().frame(width: 48, alignment: .trailing)
            Text(average).frame(width: 42, alignment: .trailing)
            Text(budget).frame(width: 44, alignment: .trailing).padding(.trailing, 4)
        }
        .font(.system(size: height * 0.58, weight: bold ? .semibold : .regular)).monospacedDigit().lineLimit(1)
        .frame(height: height)
    }
}
