import Foundation
import GiroCrabCore

/// „Haushaltsbuch“ (docs/AUSWERTUNG_UI.md): what counts, who bears what, the merchants and the check against the bank.

/// The accounts that count, as the chips „Zählt mit“ offer them.
enum BookAccounts: String, CaseIterable, Identifiable {
    case giro, savings, loans, cash
    var id: String { rawValue }

    var title: String {
        switch self {
        case .giro: String(localized: "Girokonten")
        case .savings: String(localized: "Sparkonten & Depots")
        case .loans: String(localized: "Kredite")
        case .cash: String(localized: "Bargeld")
        }
    }

    init(_ kind: AccountKind) {
        switch kind {
        case .savings, .timeDeposit, .buildingSavings, .brokerage: self = .savings
        case .loan: self = .loans
        case .cash: self = .cash
        default: self = .giro
        }
    }

    static let key = "analysis.book.accounts"
    static let standard = "giro"
    static func decode(_ raw: String) -> Set<BookAccounts> { Set(raw.split(separator: ",").compactMap { BookAccounts(rawValue: String($0)) }) }
    static func encode(_ set: Set<BookAccounts>) -> String { allCases.filter(set.contains).map(\.rawValue).joined(separator: ",") }
}

/// Accounts several people pay into, and how their costs are shared. Stored in the vault.
struct SharedAccounts: Codable, Equatable {
    enum Mode: String, Codable, CaseIterable, Identifiable {
        case deposits, equal, fixed, together
        var id: String { rawValue }
        var title: String {
            switch self {
            case .deposits: String(localized: "Nach Einzahlungen")
            case .equal: String(localized: "Zu gleichen Teilen")
            case .fixed: String(localized: "Fester Anteil")
            case .together: String(localized: "Nicht aufteilen")
            }
        }
    }

    var accounts: Set<Int64> = []
    var mode = Mode.deposits
    /// `.fixed`: percent of the first of two persons.
    var percent = 50

    static let settingKey = "analysis.shared_accounts"
    static func decode(_ text: String?) -> SharedAccounts {
        text.flatMap { $0.data(using: .utf8) }.flatMap { try? JSONDecoder().decode(SharedAccounts.self, from: $0) } ?? .init()
    }
    var encoded: String { (try? JSONEncoder().encode(self)).flatMap { String(data: $0, encoding: .utf8) } ?? "" }
}

/// What one person earns and pays.
struct PersonShare: Identifiable, Equatable {
    let person: MonthMatrix.Person
    var income: Int64 = 0
    var fixed: Int64 = 0
    var flexible: Int64 = 0
    /// Costs by main category (`groupKey`).
    var groups: [String: Int64] = [:]
    var id: String { person.key }
    var costs: Int64 { fixed + flexible }
}

/// Everything paid to one merchant in the year.
struct MerchantSum: Identifiable, Equatable {
    let key: String
    let name: String
    let category: String
    let months: [Int64]
    let entries: [MonthMatrix.Entry]
    var id: String { key }
    var total: Int64 { months.reduce(0, +) }
}

extension MonthData {
    /// Only what is on accounts that count. Without savings accounts, what goes there is no item either;
    /// a choice that leaves nothing of the accounts ticked on the left counts them all.
    func counting(_ kinds: Set<BookAccounts>) -> MonthData {
        let ids = countedAccounts(kinds)
        var out = self
        let savings = kinds.contains(.savings) || ids.allSatisfy { accounts[$0] == .savings }
        out.entries = entries.filter { ids.contains($0.accountID) && (savings || $0.section != .savings) }
        return out
    }

    /// The check of the accounts that count, of one person or of all.
    func accountChecks(_ kinds: Set<BookAccounts>, person: String?) -> [AccountCheck] {
        let ids = countedAccounts(kinds)
        return checks.filter { ids.contains($0.account) && (person == nil || accountPersons[$0.account] == person) }
    }

    func countedAccounts(_ kinds: Set<BookAccounts>) -> Set<Int64> {
        let chosen = Set(accounts.filter { kinds.contains($0.value) }.keys)
        return chosen.isEmpty ? Set(accounts.keys) : chosen
    }

    /// Whether the choice fits none of the accounts ticked on the left.
    func ignores(_ kinds: Set<BookAccounts>) -> Bool { !accounts.isEmpty && !accounts.contains { kinds.contains($0.value) } }

    /// Who bears how much. It counts whose account paid; shared accounts are split as chosen.
    func shares(_ shared: SharedAccounts) -> [PersonShare] {
        let split = shared.accounts, common = MonthMatrix.Person(key: "shared", name: String(localized: "Gemeinsam"))
        let persons = persons + (shared.mode == .together && !split.isEmpty ? [common] : [])
        let own = self.persons.filter { p in entries.contains { $0.person == p && !split.contains($0.accountID) } }
        var out = Dictionary(uniqueKeysWithValues: persons.map { ($0.key, PersonShare(person: $0)) })
        for e in entries where e.section != .savings {
            let parts = split.contains(e.accountID) && shared.mode == .together ? [(common.key, e.shown)] : split.contains(e.accountID) ? Self.divide(e.shown, by: weights(e.accountID, persons: own, shared)) : [(e.person.key, e.shown)]
            for (key, cents) in parts.isEmpty ? [(e.person.key, e.shown)] : parts {
                switch e.section {
                case .income: out[key]?.income += cents
                case .fixed: out[key]?.fixed += cents; out[key]?.groups[e.groupKey, default: 0] += cents
                case .flexible: out[key]?.flexible += cents; out[key]?.groups[e.groupKey, default: 0] += cents
                case .savings: break
                }
            }
        }
        return persons.compactMap { out[$0.key] }.filter { $0.income != 0 || $0.costs != 0 }
    }

    private func weights(_ account: Int64, persons: [MonthMatrix.Person], _ shared: SharedAccounts) -> [(String, Int64)] {
        let equal = persons.map { ($0.key, Int64(1)) }
        switch shared.mode {
        case .deposits:
            let paid = persons.map { ($0.key, deposits[account]?[$0.key] ?? 0) }
            return paid.contains { $0.1 > 0 } ? paid : equal
        case .fixed where persons.count == 2:
            return [(persons[0].key, Int64(shared.percent)), (persons[1].key, Int64(100 - shared.percent))]
        default: return equal
        }
    }

    /// Cents stay whole: the last one takes what rounding leaves.
    static func divide(_ cents: Int64, by weights: [(String, Int64)]) -> [(String, Int64)] {
        let all = weights.reduce(0) { $0 + $1.1 }
        guard all > 0 else { return [] }
        var open = cents
        return weights.enumerated().map { i, w in
            let part = i == weights.count - 1 ? open : Int64((Double(cents) * Double(w.1) / Double(all)).rounded())
            open -= part
            return (w.0, part)
        }
    }

    /// Costs by merchant, the largest first.
    var merchants: [MerchantSum] {
        Dictionary(grouping: entries.filter { $0.section.isCost && !$0.merchantKey.isEmpty }, by: \.merchantKey).map { key, list in
            var months = [Int64](repeating: 0, count: 12)
            for e in list where (0..<12).contains(e.month) { months[e.month] += e.shown }
            let category = Dictionary(grouping: list, by: \.group).max { ($0.value.count, $1.key) < ($1.value.count, $0.key) }?.key ?? ""
            return MerchantSum(key: key, name: list[0].payee, category: category, months: months,
                               entries: list.sorted { ($0.date, $0.bookingID) > ($1.date, $1.bookingID) })
        }.sorted { ($1.total, $0.name) < ($0.total, $1.name) }
    }
}

// MARK: - Check against the bank

/// What the bank said an account held at the end of a day.
struct BankObservation: Codable, Equatable {
    var date: String
    var cents: Int64
}

/// Balances reported by the bank, one per account and month. The core keeps only the latest one, and the balance
/// history is calculated backwards from it, so a booking that is missing shows only against these. Stored in the vault.
struct BankBook: Codable, Equatable {
    /// Account id → month ("2026-07") → balance.
    var balances: [String: [String: BankObservation]] = [:]
    /// Account id → month → difference the user accepted.
    var accepted: [String: [String: Int64]] = [:]

    static let settingKey = "analysis.bank_balances"
    static func decode(_ text: String?) -> BankBook {
        text.flatMap { $0.data(using: .utf8) }.flatMap { try? JSONDecoder().decode(BankBook.self, from: $0) } ?? .init()
    }
    var encoded: String {
        let coder = JSONEncoder()
        coder.outputFormatting = .sortedKeys
        return (try? coder.encode(self)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }

    /// The last balance of a month stays.
    mutating func note(_ o: BankObservation, account: Int64) {
        let month = String(o.date.prefix(7))
        guard month.count == 7, (balances["\(account)"]?[month]?.date ?? "") <= o.date else { return }
        balances["\(account)", default: [:]][month] = o
    }

    func observations(_ account: Int64) -> [BankObservation] {
        (balances["\(account)"] ?? [:]).values.sorted { $0.date < $1.date }
    }
}

/// One account over the year: calculated and reported balance at the end of each month.
struct AccountCheck: Equatable {
    let account: Int64
    /// Balance at the end of the month as the bank has it (from the bookings where it said nothing); index 0 = before January.
    var bank: [Int64?] = Array(repeating: nil, count: 13)
    /// What all bookings of the month add up to.
    var net = [Int64](repeating: 0, count: 12)
    /// Bank minus calculated; nil = the bank's balance was not noted in this month or there is none before it.
    var difference: [Int64?] = Array(repeating: nil, count: 12)
    var accepted: Set<Int> = []
    /// Months with a balance of the bank ("2026-07").
    var noted: [String] = []

    /// - Parameters:
    ///   - history: balance at the end of a day, calculated from today's balance and the bookings.
    ///   - sameDay: amounts booked on a day, the latest last: a balance fetched at noon lacks the ones that came later.
    init(account: Int64, year: Int, today: String, observations: [BankObservation], accepted: [String: Int64],
         history: (String) -> Int64?, sameDay: (String) -> [Int64]) {
        self.account = account
        // how far the bank is from the calculation at each note
        var offsets: [(month: String, date: String, cents: Int64)] = []
        for o in observations {
            guard let calculated = history(o.date) else { continue }
            let plain = o.cents - calculated
            var offset = plain
            if let before = offsets.last?.cents ?? (observations.count > 1 ? 0 : nil), plain != before {
                var later: Int64 = 0
                for amount in sameDay(o.date).reversed() {
                    later += amount
                    if plain + later == before { offset = before; break }
                }
            }
            offsets.append((String(o.date.prefix(7)), o.date, offset))
        }
        func month(_ m: Int) -> String { m < 0 ? "\(year - 1)-12" : String(format: "%04d-%02d", year, m + 1) }
        func offset(_ m: Int) -> Int64 { (offsets.last { $0.month <= month(m) } ?? offsets.first)?.cents ?? 0 }
        func balance(_ m: Int) -> Int64? {
            guard month(m) <= String(today.prefix(7)) else { return nil }
            return history(min(Self.lastDay(month(m)), today))
        }
        noted = offsets.map(\.month)
        for m in -1..<12 { bank[m + 1] = balance(m).map { $0 + offset(m) } }
        for m in 0..<12 {
            if let a = balance(m - 1), let b = balance(m) { net[m] = b - a }
            guard let before = offsets.last(where: { $0.month < month(m) }), let next = offsets.first(where: { $0.month >= month(m) }) else { continue }
            let d = next.cents - before.cents
            // between two notes that differ, only the month of the later one can say so
            guard d == 0 || next.month == month(m) else { continue }
            difference[m] = d
            if d != 0, accepted[month(m)] == d { self.accepted.insert(m) }
        }
    }

    static func lastDay(_ month: String) -> String {
        let p = month.split(separator: "-").compactMap { Int($0) }
        guard p.count == 2 else { return month + "-31" }
        let days = p[1] == 2 ? (p[0] % 4 == 0 && (p[0] % 100 != 0 || p[0] % 400 == 0) ? 29 : 28) : [4, 6, 9, 11].contains(p[1]) ? 30 : 31
        return String(format: "%@-%02d", month, days)
    }
}

/// All counted accounts together, as the rows below „Übrig“ show it.
struct BookCheck: Equatable {
    enum State: Equatable { case unknown, fits, accepted, differs }

    let start: [Int64?]
    /// What went to or came from accounts that do not count, and everything else that is neither income nor costs.
    let others: [Int64]
    let expected: [Int64?]
    let bank: [Int64?]
    let difference: [Int64]
    let state: [State]

    init(_ checks: [AccountCheck], left: [Int64]) {
        func sum(_ m: Int) -> Int64? { checks.isEmpty || checks.contains { $0.bank[m] == nil } ? nil : checks.reduce(0) { $0 + ($1.bank[m] ?? 0) } }
        start = (0..<12).map { sum($0) }
        bank = (0..<12).map { sum($0 + 1) }
        let gaps = (0..<12).map { m in checks.reduce(Int64(0)) { $0 + ($1.difference[m] ?? 0) } }
        let net = (0..<12).map { m in checks.reduce(Int64(0)) { $0 + $1.net[m] } }
        let begin = start, end = bank
        difference = gaps
        others = (0..<12).map { end[$0] == nil ? 0 : net[$0] - left[$0] }
        expected = (0..<12).map { m in end[m] == nil ? nil : begin[m].map { $0 + net[m] } }
        state = (0..<12).map { m in
            let known = checks.filter { $0.difference[m] != nil }
            if known.isEmpty { return .unknown }
            let open = known.filter { $0.difference[m] != 0 }
            return open.isEmpty ? .fits : open.allSatisfy { $0.accepted.contains(m) } ? .accepted : .differs
        }
    }
}

extension AppModel {
    /// Notes what the bank reported at the last refresh (called after every one).
    nonisolated static func noteBankBalances(_ vault: Vault, accounts: [Account]) throws {
        let reported = accounts.filter {
            $0.connectionId != nil && $0.lastFetchUnix != nil && !$0.balanceDerived && $0.currency == "EUR" && $0.archivedUnix == nil && checksBalance($0.kind)
        }
        guard !reported.isEmpty else { return }
        let old = BankBook.decode(try vault.getSetting(key: BankBook.settingKey))
        var new = old
        for a in reported where a.balanceDate.count >= 10 { new.note(.init(date: String(a.balanceDate.prefix(10)), cents: a.balanceCents), account: a.id) }
        if new != old { try vault.setSetting(key: BankBook.settingKey, value: new.encoded) }
    }

    /// Accounts whose balance is the sum of their bookings.
    nonisolated static func checksBalance(_ kind: AccountKind) -> Bool {
        switch kind {
        case .checking, .savings, .timeDeposit, .paymentService, .cash: true
        default: false
        }
    }

    func noteBankBalances() {
        let accounts = allAccounts
        Task { _ = try? await vaultOffMain { try AppModel.noteBankBalances($0, accounts: accounts) } }
    }

    func changeBankBook(_ change: @escaping @Sendable (inout BankBook) -> Void) async {
        _ = try? await vaultOffMain { vault in
            var book = BankBook.decode(try vault.getSetting(key: BankBook.settingKey))
            change(&book)
            try vault.setSetting(key: BankBook.settingKey, value: book.encoded)
        }
    }

    func setSharedAccounts(_ shared: SharedAccounts) async {
        _ = try? await vaultOffMain { try $0.setSetting(key: SharedAccounts.settingKey, value: shared.encoded) }
    }

    static let pinnedMerchantsKey = "analysis.pinned_merchants"
    func setPinnedMerchants(_ keys: [String]) async {
        _ = try? await vaultOffMain { try $0.setSetting(key: AppModel.pinnedMerchantsKey, value: keys.joined(separator: "\n")) }
    }
}
