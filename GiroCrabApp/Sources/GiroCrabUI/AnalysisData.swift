import Foundation
import GiroCrabCore

/// The period the Auswertung looks at (docs/AUSWERTUNG_UI.md).
enum AnalysisPeriod: String, CaseIterable, Identifiable {
    case thisMonth, lastMonth, thisYear, lastYear
    var id: String { rawValue }

    var title: String {
        switch self {
        case .thisMonth: String(localized: "Dieser Monat")
        case .lastMonth: String(localized: "Letzter Monat")
        case .thisYear: String(localized: "Dieses Jahr")
        case .lastYear: String(localized: "Letztes Jahr")
        }
    }

    var isYear: Bool { self == .thisYear || self == .lastYear }

    /// First and last day (inclusive) of the period around `now`.
    func range(now: Date, calendar: Calendar = .current) -> AnalysisRange {
        let unit: Calendar.Component = isYear ? .year : .month
        let back = (self == .lastMonth || self == .lastYear) ? -1 : 0
        let start = calendar.dateInterval(of: unit, for: now)!.start
        let from = calendar.date(byAdding: unit, value: back, to: start)!
        return AnalysisRange(from: from, unit: unit, calendar: calendar)
    }
}

/// What the period is compared with.
enum AnalysisComparison: String, CaseIterable, Identifiable {
    case previousPeriod, previousYear
    var id: String { rawValue }

    var title: String {
        switch self {
        case .previousPeriod: String(localized: "Vorperiode")
        case .previousYear: String(localized: "Vorjahr")
        }
    }
}

/// One month or one year, as the ISO days the core filters take.
struct AnalysisRange: Equatable {
    let from: Date
    let unit: Calendar.Component
    let calendar: Calendar

    var to: Date { calendar.date(byAdding: DateComponents(day: -1), to: calendar.date(byAdding: unit, value: 1, to: from)!)! }
    var fromISO: String { Self.iso(from, calendar) }
    var toISO: String { Self.iso(to, calendar) }

    func shifted(by comparison: AnalysisComparison) -> AnalysisRange {
        let step: Calendar.Component = comparison == .previousYear ? .year : unit
        return AnalysisRange(from: calendar.date(byAdding: step, value: -1, to: from)!, unit: unit, calendar: calendar)
    }

    /// The twelve months ending with the month of `from` (oldest first).
    func lastTwelveMonths() -> [AnalysisRange] {
        let month = calendar.dateInterval(of: .month, for: unit == .year ? to : from)!.start
        return (0..<12).reversed().map {
            AnalysisRange(from: calendar.date(byAdding: .month, value: -$0, to: month)!, unit: .month, calendar: calendar)
        }
    }

    static func iso(_ date: Date, _ calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    static func == (a: AnalysisRange, b: AnalysisRange) -> Bool { a.from == b.from && a.unit == b.unit }
}

/// One piece of the ring: a category (with its subcategories) and its share.
struct AnalysisSlice: Identifiable, Equatable {
    let id: Int64
    let name: String
    let colorHex: String
    let symbol: String
    /// Always positive: what went out (Ausgaben) or came in (Einnahmen).
    let cents: Int64
    /// The same in the comparison period; nil when it had nothing there.
    let previousCents: Int64?
    let hasChildren: Bool

    /// Change against the comparison period in percent; nil without a comparison value.
    var change: Double? { AnalysisData.change(cents, previousCents) }
}

enum AnalysisData {
    /// The categories directly below `parent` (nil = top level) with money in the given direction,
    /// largest first. `categories` / `previous` come from `list_categories_filtered_amount` with the
    /// direction filter set, so a category's total has one sign only.
    static func slices(_ categories: [GiroCrabCore.Category], previous: [GiroCrabCore.Category], parent: Int64?,
                       expenses: Bool) -> [AnalysisSlice] {
        let before = Dictionary(previous.map { ($0.id, amount($0.totalCents, expenses)) }, uniquingKeysWith: { a, _ in a })
        let parents = Set(categories.compactMap(\.parentId))
        return categories
            .filter { $0.parentId == parent }
            .compactMap { c -> AnalysisSlice? in
                let cents = amount(c.totalCents, expenses)
                guard cents > 0 else { return nil }
                let prev = before[c.id].flatMap { $0 > 0 ? $0 : nil }
                return AnalysisSlice(id: c.id, name: c.name, colorHex: c.colorHex, symbol: c.sfSymbol,
                                     cents: cents, previousCents: prev, hasChildren: parents.contains(c.id))
            }
            .sorted { $0.cents > $1.cents }
    }

    /// The top-level total in the direction (what the ring adds up to at the first level).
    static func total(_ categories: [GiroCrabCore.Category], expenses: Bool) -> Int64 {
        categories.filter { $0.parentId == nil }.reduce(0) { $0 + max(0, amount($1.totalCents, expenses)) }
    }

    /// Percent change from `before` to `now`; nil without a value before.
    static func change(_ now: Int64, _ before: Int64?) -> Double? {
        guard let before, before > 0 else { return nil }
        return Double(now - before) / Double(before) * 100
    }

    /// Path from the top down to `id` (for the breadcrumb), as categories.
    static func path(to id: Int64?, in categories: [GiroCrabCore.Category]) -> [GiroCrabCore.Category] {
        var out: [GiroCrabCore.Category] = []
        var next = id
        while let current = next, let c = categories.first(where: { $0.id == current }) {
            out.insert(c, at: 0)
            next = c.parentId
        }
        return out
    }

    private static func amount(_ total: Int64, _ expenses: Bool) -> Int64 { expenses ? -total : total }
}


/// Private income statement ("GuV", Haushaltsrechnung) as banks ask for it (docs/AUSWERTUNG_UI.md):
/// income by source, expenses in the groups of a bank's self-disclosure, and what is left.
/// Transfers between own accounts are neither income nor expense.
enum HouseholdStatement {
    struct Line: Identifiable, Equatable {
        let name: String
        let cents: Int64
        var id: String { name }
    }

    struct Statement: Equatable {
        var income: [Line]
        var expenses: [Line]
        var incomeTotal: Int64 { income.reduce(0) { $0 + $1.cents } }
        var expenseTotal: Int64 { expenses.reduce(0) { $0 + $1.cents } }
        var surplus: Int64 { incomeTotal - expenseTotal }
    }

    /// The expense groups of a bank's household calculation, found by words in the category name;
    /// everything else is "Lebenshaltung".
    static let groups: [(title: String, keywords: [String])] = [
        (String(localized: "Wohnen und Nebenkosten"), ["wohn", "miete", "energie", "nebenkosten", "strom", "heiz"]),
        (String(localized: "Kredite und Raten"), ["kredit", "darlehen", "rate"]),
        (String(localized: "Versicherungen"), ["versicherung"]),
        (String(localized: "Sparen und Vorsorge"), ["spar", "invest", "vorsorge", "depot"]),
        (String(localized: "Mobilität"), ["mobil", "auto", "kfz", "tank"]),
    ]

    private static func isTransfer(_ c: GiroCrabCore.Category) -> Bool { c.name.lowercased().contains("umbuchung") }

    /// `income` / `expenses`: `list_categories_filtered_amount` with the direction set; amounts are
    /// divided by `months` (1 = the totals of the period).
    static func make(income: [GiroCrabCore.Category], expenses: [GiroCrabCore.Category], months: Int) -> Statement {
        let n = Int64(max(1, months))
        let topIncome = income.filter { $0.parentId == nil && !isTransfer($0) && $0.totalCents > 0 }
        // a single income category ("Einnahmen") says little: show its subcategories instead
        var incomeSource = topIncome
        if topIncome.count == 1, let only = topIncome.first {
            let kids = income.filter { $0.parentId == only.id && $0.totalCents > 0 }
            let rest = only.totalCents - kids.reduce(0) { $0 + $1.totalCents }
            incomeSource = kids
            if rest > 0 {
                var other = only
                other.name = String(localized: "Sonstige Einnahmen")
                other.ownTotalCents = rest
                other.totalCents = rest
                other.transactionCount = 0
                incomeSource.append(other)
            }
        }
        let incomeLines = incomeSource.map { Line(name: $0.name, cents: $0.totalCents / n) }.sorted { $0.cents > $1.cents }
        var byGroup: [String: Int64] = [:]
        let living = String(localized: "Lebenshaltung")
        for c in expenses where c.parentId == nil && !isTransfer(c) && c.totalCents < 0 {
            let name = c.name.lowercased()
            let group = groups.first { g in g.keywords.contains { name.contains($0) } }?.title ?? living
            byGroup[group, default: 0] += -c.totalCents
        }
        let order = groups.map(\.title) + [living]
        let expenseLines = order.compactMap { title in byGroup[title].map { Line(name: title, cents: $0 / n) } }
        return Statement(income: incomeLines, expenses: expenseLines)
    }
}
