import Foundation
import GiroCrabCore

/// „Haushaltsbuch“ (docs/AUSWERTUNG_UI.md): what every item brought in or cost in each month of a year,
/// in sections that fold: Einnahmen (per person), Fixkosten, Flexible Kosten, Sparen.
struct MonthMatrix: Equatable {
    enum Section: String, CaseIterable, Sendable {
        case income, fixed, flexible, savings

        var title: String {
            switch self {
            case .income: String(localized: "Einnahmen")
            case .fixed: String(localized: "Fixkosten")
            case .flexible: String(localized: "Flexible Kosten")
            case .savings: String(localized: "Sparen & Investieren")
            }
        }
        var isCost: Bool { self == .fixed || self == .flexible }
    }

    /// One amount of one booking (a split booking has several), already in its place.
    struct Entry: Equatable, Sendable {
        let bookingID: Int64
        let date: String
        let person: Person
        let payee: String
        let section: Section
        let groupKey: String
        let group: String
        let itemKey: String
        let item: String
        /// The category "fix / flexibel" is set on; nil for income and uncategorized.
        var categoryID: Int64?
        var groupCategoryID: Int64?
        /// Positive = money came in.
        let cents: Int64
        var accountID: Int64 = 0
        var merchantKey = ""

        var month: Int { Int(date.dropFirst(5).prefix(2)).map { $0 - 1 } ?? 0 }
        /// As the table shows it: what came in for income, what went out for everything else.
        var shown: Int64 { section == .income ? cents : -cents }
    }

    struct Person: Hashable, Sendable {
        let key: String
        let name: String
    }

    struct Row: Identifiable, Equatable {
        let id: String
        let name: String
        let section: Section
        /// 0 section, 1 group, 2 item.
        let level: Int
        var months: [Int64]
        /// For the months so far, like the sum beside it.
        var budget: Int64?
        var categoryID: Int64?
        var children: [Row] = []
        var isPerson = false

        var total: Int64 { months.reduce(0, +) }

        /// Months clearly dearer than usual. Only for flexible costs: an insurance due every quarter is no surprise.
        var outliers: Set<Int> {
            guard section == .flexible else { return [] }
            let used = months.filter { $0 > 0 }.sorted()
            guard used.count >= 4 else { return [] }
            let usual = used.count % 2 == 1 ? used[used.count / 2] : (used[used.count / 2 - 1] + used[used.count / 2]) / 2
            return Set(months.indices.filter { months[$0] * 4 > usual * 5 && months[$0] - usual > 2500 })
        }
    }

    let year: Int
    /// Months to divide by: twelve, or those begun in the running year.
    let elapsed: Int
    let rows: [Row]

    var left: [Int64] {
        (0..<12).map { m in rows.reduce(0) { $0 + ($1.section == .income ? $1.months[m] : -$1.months[m]) } }
    }
    var hasBudget: Bool { rows.contains { $0.budget != nil || $0.children.contains { $0.budget != nil } } }
    subscript(_ section: Section) -> Row? { rows.first { $0.section == section } }

    static func elapsedMonths(year: Int, now: Date = Date(), calendar: Calendar = .current) -> Int {
        let c = calendar.dateComponents([.year, .month], from: now)
        return c.year == year ? c.month ?? 12 : 12
    }

    /// - Parameters:
    ///   - budgets: monthly budget of a category.
    ///   - order: place of a category (by id) or person (by key) in the sidebar; without one, the largest comes first.
    init(year: Int, elapsed: Int, entries: [Entry], budgets: [Int64: Int64], order: [String: Int] = [:]) {
        self.year = year
        self.elapsed = max(1, elapsed)
        let factor = Int64(max(1, elapsed))
        func sums(_ list: [Entry]) -> [Int64] {
            var out = [Int64](repeating: 0, count: 12)
            for e in list where (0..<12).contains(e.month) { out[e.month] += e.shown }
            return out
        }
        func place(_ r: Row) -> Int {
            let key = String(r.id.split(separator: "/", omittingEmptySubsequences: false).last ?? "")
            return order[key] ?? (r.section == .income && r.level == 2 ? MonthClassifier.incomeRank(key) : Int.max)
        }
        func inOrder(_ a: Row, _ b: Row) -> Bool {
            let x = place(a), y = place(b)
            return x != y ? x < y : (b.total, a.name) < (a.total, b.name)
        }
        // a category with fixed and flexible parts is in both sections: its own budget then fits neither
        let split = Dictionary(grouping: entries.filter { $0.section.isCost }, by: \.groupKey)
            .filter { Set($0.value.map(\.section)).count > 1 }.keys
        rows = Section.allCases.compactMap { section in
            let inSection = entries.filter { $0.section == section }
            if inSection.isEmpty && section == .savings { return nil }
            var groups = Dictionary(grouping: inSection, by: \.groupKey).map { key, list -> Row in
                var items = Dictionary(grouping: list, by: \.itemKey).map { itemKey, part in
                    Row(id: "\(section.rawValue)/\(key)/\(itemKey)", name: part[0].item, section: section, level: 2, months: sums(part),
                        budget: part[0].categoryID.flatMap { budgets[$0] }.map { $0 * factor }, categoryID: part[0].categoryID)
                }.sorted(by: inOrder)
                let own = split.contains(key) ? nil : list[0].groupCategoryID.flatMap { budgets[$0] }.map { $0 * factor }
                let parts = items.compactMap(\.budget)
                if items.count == 1, items[0].name == list[0].group { items = [] }
                return Row(id: "\(section.rawValue)/\(key)", name: list[0].group, section: section, level: 1, months: sums(list),
                           budget: own ?? (parts.isEmpty ? nil : parts.reduce(0, +)),
                           categoryID: list[0].groupCategoryID, children: items, isPerson: section == .income)
            }.sorted(by: inOrder)
            // one person only: their kinds of income stand directly below "Einnahmen"
            if section == .income, groups.count == 1, !groups[0].children.isEmpty {
                groups = groups[0].children.map { r in
                    Row(id: r.id, name: r.name, section: r.section, level: 1, months: r.months)
                }
            }
            let parts = groups.compactMap(\.budget)
            return Row(id: section.rawValue, name: section.title, section: section, level: 0, months: sums(inSection),
                       // a sum of some would be compared with the costs of all
                       budget: parts.isEmpty || parts.count < groups.count ? nil : parts.reduce(0, +), children: groups)
        }
    }
}

/// Puts bookings into the sections of `MonthMatrix`.
struct MonthClassifier {
    /// What the classifier needs of a booking or of one part of a split booking.
    struct Input {
        var bookingID: Int64 = 0
        var date: String
        var person = MonthMatrix.Person(key: "", name: "")
        var payee = ""
        var text = ""
        var categoryID: Int64?
        var isSalary = false
        var isSaving = false
        var isLoan = false
        /// From the core (`booking_kpi_shares`): what counts as income and as expense (negative = spent).
        var income: Int64 = 0
        var expense: Int64 = 0
        var accountID: Int64 = 0
        var merchantKey = ""
    }

    private let byID: [Int64: GiroCrabCore.Category]
    private let single: Int64?
    private let overrides: [Int64: Bool]

    /// - Parameter overrides: categories the user put under fixed (true) or flexible costs (false).
    init(categories: [GiroCrabCore.Category], overrides: [Int64: Bool] = [:]) {
        byID = Dictionary(categories.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let top = categories.filter { $0.parentId == nil }
        single = top.count == 1 && categories.count > 1 ? top[0].id : nil
        self.overrides = overrides
    }

    func entries(_ b: Input) -> [MonthMatrix.Entry] {
        var out: [MonthMatrix.Entry] = []
        let path = path(b.categoryID)
        let group = path.first, item = path.dropFirst().first ?? path.first
        if b.income != 0 {
            let kind = Self.incomeKind(text: b.payee + " " + b.text, category: path.last?.editName, isSalary: b.isSalary)
            out.append(.init(bookingID: b.bookingID, date: b.date, person: b.person, payee: b.payee, section: .income,
                             groupKey: b.person.key, group: b.person.name.isEmpty ? String(localized: "Ohne Person") : b.person.name,
                             itemKey: kind, item: kind, cents: b.income, accountID: b.accountID, merchantKey: b.merchantKey))
        }
        if b.expense != 0 {
            let section: MonthMatrix.Section = b.isSaving ? .savings : isFixed(b.categoryID, path: path, isLoan: b.isLoan) ? .fixed : .flexible
            let none = String(localized: "Ohne Kategorie")
            out.append(.init(bookingID: b.bookingID, date: b.date, person: b.person, payee: b.payee, section: section,
                             groupKey: group.map { "\($0.id)" } ?? "none", group: group?.name ?? none,
                             itemKey: item.map { "\($0.id)" } ?? "none", item: item?.name ?? none,
                             categoryID: item?.id, groupCategoryID: group?.id, cents: b.expense, accountID: b.accountID, merchantKey: b.merchantKey))
        }
        return out
    }

    // MARK: - Categories

    /// Categories that only hold others together ("1.0 Buchungen", "1.2 Ausgaben") say nothing in the table.
    private static let holders: Set<String> = ["buchungen", "einnahmen", "ausgaben", "einkommen", "kosten", "income", "expenses"]
    private static let fixedHolders: Set<String> = ["fixkosten", "fixe ausgaben", "fixe kosten", "fixed costs"]
    private static let flexibleHolders: Set<String> = ["flexible kosten", "variable kosten", "variable ausgaben", "flexible ausgaben", "variable costs"]

    /// The name without a number in front ("1.2 Ausgaben" → "ausgaben").
    static func plain(_ name: String) -> String {
        String(name.lowercased().drop { $0.isNumber || $0 == "." || $0 == " " || $0 == ")" }).trimmingCharacters(in: .whitespaces)
    }

    private func full(_ id: Int64?) -> [GiroCrabCore.Category] {
        var out: [GiroCrabCore.Category] = []
        var next = id
        while let current = next, let c = byID[current], out.count < 20 { out.insert(c, at: 0); next = c.parentId }
        return out
    }

    /// From the main category down, without the ones that only hold others.
    func path(_ id: Int64?) -> [GiroCrabCore.Category] {
        let all = full(id)
        let rest = all.drop {
            let name = Self.plain($0.editName)
            return ($0.id == single && all.count > 1) || Self.holders.contains(name) || Self.fixedHolders.contains(name) || Self.flexibleHolders.contains(name)
        }
        return Array(rest)
    }

    // MARK: - Fixed or flexible

    private static let fixedWords = [
        "miete", "nebenkosten", "strom", "gas", "heiz", "wasser", "energie", "wohn", "internet", "telefon", "mobilfunk", "handy", "rundfunk",
        "versicherung", "abo", "streaming", "mitglied", "verein", "beitrag", "beiträge", "kredit", "darlehen", "rate", "leasing", "steuer",
        "kita", "kindergarten", "betreuung", "schule", "gebühr", "deutschlandticket", "monatskarte", "unterhalt", "vertrag", "verträge", "garage",
        "rent", "insurance", "subscription", "loan", "utilities",
    ]
    private static let flexibleWords = [
        "möbel", "einricht", "baumarkt", "garten", "reparatur", "haushalt", "tank", "parken", "taxi", "werkstatt", "restaurant", "kantine",
    ]

    /// nil = the name does not say.
    static func guess(_ name: String) -> Bool? {
        let name = plain(name)
        if flexibleWords.contains(where: name.contains) { return false }
        // short words only as a word of their own ("Gas", not "Gastronomie"; "Rate", not "Beratung")
        let words = Set(name.split { !$0.isLetter }.map(String.init))
        return fixedWords.contains { $0.count <= 4 ? words.contains($0) || words.contains($0 + "n") || words.contains($0 + "s") : name.contains($0) } ? true : nil
    }

    private func isFixed(_ id: Int64?, path: [GiroCrabCore.Category], isLoan: Bool) -> Bool {
        let all = full(id)
        for c in all.reversed() { if let choice = overrides[c.id] { return choice } }
        for c in all.reversed() {
            let name = Self.plain(c.editName)
            if Self.fixedHolders.contains(name) { return true }
            if Self.flexibleHolders.contains(name) { return false }
        }
        if isLoan || path.last?.effectiveRole == .loan { return true }
        for c in path.prefix(2).reversed() { if let guess = Self.guess(c.editName) { return guess } }
        return false
    }

    // MARK: - Kinds of income

    /// Payments known by their text. Order matters: the Familienkasse pays the Kinderzuschlag, too.
    private static let benefits: [(title: String, words: [String])] = [
        (String(localized: "Kinderzuschlag"), ["kinderzuschlag"]),
        (String(localized: "Kindergeld"), ["kindergeld", "familienkasse"]),
        (String(localized: "Elterngeld"), ["elterngeld"]),
        (String(localized: "Wohngeld"), ["wohngeld"]),
        (String(localized: "Mutterschaftsgeld"), ["mutterschaftsgeld"]),
        (String(localized: "Unterhaltsvorschuss"), ["unterhaltsvorschuss"]),
        (String(localized: "Arbeitslosengeld"), ["arbeitslosengeld"]),
        (String(localized: "Bürgergeld"), ["bürgergeld", "buergergeld"]),
        (String(localized: "Krankengeld"), ["krankengeld"]),
        (String(localized: "BAföG"), ["bafög", "bafoeg"]),
        (String(localized: "Rente"), ["rentenservice", "altersrente", "deutsche rentenversicherung"]),
        (String(localized: "Zuwendungen"), ["geldgeschenk", "geldzuwendung", "schenkung"]),
    ]

    /// Wages first, then the benefits, the user's own kinds, and what has no name of its own.
    static func incomeRank(_ kind: String) -> Int {
        if kind == String(localized: "Lohn") { return -1 }
        if let i = benefits.firstIndex(where: { $0.title == kind }) { return i }
        return kind == String(localized: "Sonstige Einnahmen") ? 1000 : 500
    }

    static func incomeKind(text: String, category: String?, isSalary: Bool) -> String {
        let text = text.lowercased(), name = category.map(plain) ?? ""
        for b in benefits where b.words.contains(where: { text.contains($0) || name.contains($0) }) { return b.title }
        let wage = String(localized: "Lohn")
        if ["lohn", "gehalt", "salary", "wage"].contains(where: name.contains) { return wage }
        if let category, !name.isEmpty, !name.hasPrefix("sonstige"), !name.hasPrefix("other") { return category }
        return isSalary ? wage : String(localized: "Sonstige Einnahmen")
    }

    // MARK: - The user's choice, stored in the vault

    static let settingKey = "analysis.cost_kinds"

    static func decode(_ text: String?) -> [Int64: Bool] {
        var out: [Int64: Bool] = [:]
        for part in (text ?? "").split(separator: ";") {
            let pair = part.split(separator: "=")
            if pair.count == 2, let id = Int64(pair[0]) { out[id] = pair[1] == "f" }
        }
        return out
    }

    static func encode(_ choice: [Int64: Bool]) -> String {
        choice.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value ? "f" : "v")" }.joined(separator: ";")
    }
}

/// Everything „Haushaltsbuch“ and its Excel file need of one year.
struct MonthData: Equatable {
    struct Order: Equatable {
        let date: String
        let person: String
        let text: String
        /// Positive = paid.
        let cents: Int64
    }

    let year: Int
    let elapsed: Int
    var entries: [MonthMatrix.Entry]
    let budgets: [Int64: Int64]
    let overrides: [Int64: Bool]
    /// Amazon: the orders of the customer account, else what was paid there.
    let orders: [Order]
    let ordersFromAccount: Bool
    /// Currencies left out: amounts are never added across currencies.
    let otherCurrencies: [String]
    /// Place of categories and persons in the sidebar (see `MonthMatrix`).
    var order: [String: Int] = [:]
    var accounts: [Int64: BookAccounts] = [:]
    /// Account → person.
    var accountPersons: [Int64: String] = [:]
    /// Paid into an account from accounts of others: account → person → cents.
    var deposits: [Int64: [String: Int64]] = [:]
    var shared = SharedAccounts()
    var checks: [AccountCheck] = []
    var pinnedMerchants: [String] = []

    /// The persons with entries, as in the sidebar.
    var persons: [MonthMatrix.Person] {
        var seen = Set<MonthMatrix.Person>()
        return entries.map(\.person).filter { seen.insert($0).inserted }.sorted {
            let a = order[$0.key] ?? Int.max, b = order[$1.key] ?? Int.max
            return a != b ? a < b : $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    func matrix(person: String? = nil) -> MonthMatrix {
        MonthMatrix(year: year, elapsed: elapsed, entries: person == nil ? entries : entries.filter { $0.person.key == person },
                    budgets: person == nil ? budgets : [:], order: order)
    }

    /// Reads the year from the vault (off the main thread: `list_transactions` enriches every row).
    static func load(_ vault: Vault, year: Int, accountIDs: [Int64], accounts: [Account], persons: [Int64: MonthMatrix.Person],
                     personOrder: [String] = [], now: Date = Date()) throws -> MonthData {
        let categories = try vault.listCategories(dateFrom: nil, dateTo: nil)
        let overrides = MonthClassifier.decode(try vault.getSetting(key: MonthClassifier.settingKey))
        let classifier = MonthClassifier(categories: categories, overrides: overrides)
        let chosen = accounts.filter { accountIDs.isEmpty || accountIDs.contains($0.id) }
        let byID = Dictionary(categories.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

        func bookings(_ ids: [Int64]) throws -> [Booking] {
            guard !ids.isEmpty else { return [] } // empty would mean every account
            return try vault.listTransactions(filter: BookingFilter(
                accountIds: ids, categoryId: nil, includeSubcategories: true, uncategorizedOnly: false, search: nil,
                dateFrom: "\(year)-01-01", dateTo: "\(year)-12-31", limit: 0, offset: 0, scope: .all, merchantKey: nil,
                direction: .all, checked: nil, wholeDays: false)).transactions
        }
        // orders are evidence for a payment that is on another account already: never counted
        let rows = try bookings(chosen.filter { $0.kind != .order }.map(\.id))
        let shares = Dictionary(try vault.bookingKpiShares(ids: rows.map(\.id)).map { ($0.bookingId, $0) }, uniquingKeysWith: { a, _ in a })

        var entries: [MonthMatrix.Entry] = []
        var others = Set<String>()
        var deposits: [Int64: [String: Int64]] = [:]
        let byIBAN = Dictionary(accounts.filter { !$0.iban.isEmpty }.map { ($0.iban.filter { !$0.isWhitespace }, $0.id) }, uniquingKeysWith: { a, _ in a })
        for b in rows {
            if b.flow == .transfer, b.amountCents > 0, b.currency == "EUR", let own = persons[b.accountId] {
                let from = byIBAN[b.counterpartyIban.filter { !$0.isWhitespace }].flatMap { persons[$0] }
                    ?? persons.values.first { !$0.name.isEmpty && b.counterparty.localizedCaseInsensitiveContains($0.name) }
                if let from, from != own { deposits[b.accountId, default: [:]][from.key, default: 0] += b.amountCents }
            }
            guard let share = shares[b.id], share.incomeCents != 0 || share.expenseCents != 0 else { continue }
            guard share.currency == "EUR" else { others.insert(share.currency); continue }
            var input = MonthClassifier.Input(date: b.bookingDate)
            input.bookingID = b.id
            input.accountID = b.accountId
            input.merchantKey = b.merchant.key.isEmpty ? b.counterparty.lowercased() : b.merchant.key
            input.person = persons[b.accountId] ?? .init(key: "", name: "")
            input.payee = b.merchantName.isEmpty ? b.counterparty : b.merchantName
            input.text = [b.counterparty, b.purpose, b.bookingText].joined(separator: " ")
            input.categoryID = b.categoryId
            input.isSalary = b.isSalary
            input.isSaving = b.flow == .investment || b.flow == .perk
            input.isLoan = b.flow == .loan
            input.income = share.incomeCents
            input.expense = share.expenseCents
            let parts = b.parts.filter { p in p.categoryId.flatMap { byID[$0] }?.effectiveRole != .neutral }
            if parts.count > 1, share.incomeCents == 0 {
                var open = share.expenseCents
                for (i, p) in parts.enumerated() {
                    input.categoryID = p.categoryId
                    input.expense = i == parts.count - 1 ? open : p.amountCents // the last takes the rest: the sum stays the core's
                    open -= input.expense
                    entries += classifier.entries(input)
                }
            } else {
                entries += classifier.entries(input)
            }
        }

        let amazon = chosen.filter { $0.connector == .amazonOrders }.map(\.id)
        let orderRows = amazon.isEmpty ? rows.filter { $0.merchant.key.hasPrefix("amazon") && $0.currency == "EUR" && $0.flow != .transfer }
            : try bookings(amazon).filter { $0.currency == "EUR" }
        let orders = orderRows.map {
            Order(date: $0.bookingDate, person: persons[$0.accountId]?.name ?? "", text: $0.cleanPurpose.isEmpty ? $0.counterparty : $0.cleanPurpose,
                  cents: -$0.amountCents)
        }.sorted { $0.date < $1.date }
        var order = Dictionary(categories.enumerated().map { ("\($0.element.id)", $0.offset) }, uniquingKeysWith: { a, _ in a })
        for (i, key) in personOrder.enumerated() { order[key] = i }
        // calculated balances at the end of every day, for the check against the bank
        let today = DateText.iso(now), notes = BankBook.decode(try vault.getSetting(key: BankBook.settingKey))
        let checks = try chosen.filter { AppModel.checksBalance($0.kind) && $0.currency == "EUR" }.map { a -> AccountCheck in
            let seen = notes.observations(a.id)
            let from = min(seen.first?.date ?? "\(year)-01-01", "\(year - 1)-12-31")
            let days = DateText.parseISODay(from).map { Calendar.current.dateComponents([.day], from: $0, to: now).day ?? 0 } ?? 0
            let history = Dictionary(try vault.balanceHistory(accountIds: [a.id], days: UInt32(max(1, days + 2))).map { ($0.date, $0.balanceCents) }, uniquingKeysWith: { _, b in b })
            return AccountCheck(account: a.id, year: year, today: today, observations: seen, accepted: notes.accepted["\(a.id)"] ?? [:],
                                history: { history[$0] }, sameDay: { day in
                let found = try? vault.listTransactions(filter: BookingFilter(
                    accountIds: [a.id], categoryId: nil, includeSubcategories: true, uncategorizedOnly: false, search: nil,
                    dateFrom: day, dateTo: day, limit: 0, offset: 0, scope: .all, merchantKey: nil, direction: .all, checked: nil, wholeDays: false))
                return (found?.transactions ?? []).filter { !$0.isPending }.sorted { $0.id < $1.id }.map(\.amountCents)
            })
        }
        return MonthData(year: year, elapsed: MonthMatrix.elapsedMonths(year: year, now: now), entries: entries,
                         budgets: Dictionary(categories.compactMap { c in c.budgetCents.map { (c.id, abs($0)) } }, uniquingKeysWith: { a, _ in a }),
                         overrides: overrides, orders: orders, ordersFromAccount: !amazon.isEmpty, otherCurrencies: others.sorted(),
                         order: order, accounts: Dictionary(uniqueKeysWithValues: chosen.filter { $0.kind != .order }.map { ($0.id, BookAccounts($0.kind)) }),
                         accountPersons: persons.mapValues(\.key), deposits: deposits, shared: SharedAccounts.decode(try vault.getSetting(key: SharedAccounts.settingKey)), checks: checks,
                         pinnedMerchants: (try vault.getSetting(key: AppModel.pinnedMerchantsKey) ?? "").split(separator: "\n").map(String.init))
    }
}

extension AppModel {
    /// Whose account it is: the top group it is in ("Anton"), else the account holder.
    var accountPersons: [Int64: MonthMatrix.Person] {
        var top: [String: MonthMatrix.Person] = [:]
        var current: MonthMatrix.Person?
        for g in namedUserGroups {
            if g.depth == 0 || current == nil { current = .init(key: g.uuid, name: g.name) }
            top[g.uuid] = current
        }
        var out: [Int64: MonthMatrix.Person] = [:]
        for a in allAccounts {
            out[a.id] = a.userGroupUuid.flatMap { top[$0] }
            if out[a.id] == nil, !a.owner.isEmpty { out[a.id] = .init(key: "owner", name: a.owner) }
        }
        // holders without a group: one key each, without the name in it
        let owners = Array(Set(out.values.filter { $0.key == "owner" }.map(\.name))).sorted()
        return out.mapValues { p in p.key == "owner" ? .init(key: "owner\(owners.firstIndex(of: p.name) ?? 0)", name: p.name) : p }
    }

    func loadMonthData(year: Int) async -> MonthData? {
        let ids = currentFilter.accountIds, accounts = allAccounts, persons = accountPersons
        let personOrder = namedUserGroups.filter { $0.depth == 0 }.map(\.uuid)
        return (try? await vaultOffMain { vault in
            try AppModel.noteBankBalances(vault, accounts: accounts)
            return try MonthData.load(vault, year: year, accountIDs: ids, accounts: accounts, persons: persons, personOrder: personOrder)
        }) ?? nil
    }

    /// Puts a category under fixed (true) or flexible costs (false); nil = decide by its name again.
    func setCostKind(_ fixed: Bool?, category: Int64) async {
        _ = try? await vaultOffMain { vault in
            var all = MonthClassifier.decode(try vault.getSetting(key: MonthClassifier.settingKey))
            all[category] = fixed
            try vault.setSetting(key: MonthClassifier.settingKey, value: MonthClassifier.encode(all))
        }
    }
}
