import Foundation
import GiroCrabCore

/// What the start page shows, loaded off the main thread in one go (docs/STARTSEITE_UI.md).
struct HomeData: Equatable {
    struct Due: Equatable, Identifiable {
        let day: String
        let name: String
        let cents: Int64
        var id: String { day + name + String(cents) }
    }

    struct Budget: Equatable, Identifiable {
        let id: Int64
        let name: String
        let spentCents: Int64
        let budgetCents: Int64
        /// Spent share of the budget (may exceed 1).
        var share: Double { budgetCents == 0 ? 0 : Double(spentCents) / Double(budgetCents) }
    }

    struct Loan: Equatable, Identifiable {
        let id: Int64
        let name: String
        let remainingCents: Int64
        let monthlyCents: Int64
        let ratePpm: Int64?
        let monthsLeft: Int?
    }

    /// What was left over in one earlier month.
    struct Month: Equatable, Identifiable {
        /// `2026-11`
        let id: String
        let leftCents: Int64
    }

    /// The months before this one, newest first; months without any booking are left out.
    var recentMonths: [Month] = []
    var monthIncome: Int64 = 0
    var monthSpent: Int64 = 0
    var forecast: [ForecastData.Point] = []
    var payments: [ForecastData.Payment] = []
    /// Everyday spending per day (negative), as in the header chart's forecast.
    var dailyCents: Int64 = 0
    var budgets: [Budget] = []
    var loans: [Loan] = []
    var lastYear = 0
    var lastYearIncome: Int64 = 0
    var lastYearSpent: Int64 = 0
    var yearBeforeSpent: Int64 = 0

    /// Not-yet-booked payments of the next seven days, in date order.
    func dueWithin(days: Int, today: String, calendar: Calendar = .current) -> [Due] {
        guard let start = AnalysisRange.parse(today, calendar),
              let end = calendar.date(byAdding: .day, value: days, to: start) else { return [] }
        let last = AnalysisRange.iso(end, calendar)
        return payments.filter { $0.day <= last }
            .sorted { $0.day < $1.day }
            .map { Due(day: max($0.day, today), name: $0.name, cents: $0.cents) }
    }

    /// The lowest expected balance with one more payment of `cents` (negative) on `day`.
    func lowest(adding cents: Int64, on day: String, balance: Int64, today: String) -> ForecastData.Point? {
        let extra = payments + [ForecastData.Payment(day: day, cents: cents, name: "")]
        return ForecastData.lowest(ForecastData.points(balance: balance, today: today, days: ForecastData.horizon, payments: extra,
                                                       dailyCents: dailyCents))
    }
}

extension HomeData {
    /// Remaining months of a loan paid with `monthly` (positive) at `ratePpm` interest per year (ppm of 1);
    /// nil when the payment does not even cover the interest.
    static func monthsToRepay(remaining: Int64, monthly: Int64, ratePpm: Int64?) -> Int? {
        guard remaining > 0 else { return 0 }
        guard monthly > 0 else { return nil }
        let r = Double(ratePpm ?? 0) / 1_000_000 / 12
        var rest = Double(remaining)
        var months = 0
        while rest > 0.5 {
            let interest = rest * r
            guard monthly > Int64(interest.rounded(.up)) else { return nil }
            rest = rest + interest - Double(monthly)
            months += 1
            if months > 1200 { return nil }
        }
        return months
    }

    /// Interest still to pay until the loan is repaid (in cents); nil when it is never repaid.
    static func interestToRepay(remaining: Int64, monthly: Int64, ratePpm: Int64?) -> Int64? {
        guard let months = monthsToRepay(remaining: remaining, monthly: monthly, ratePpm: ratePpm) else { return nil }
        let r = Double(ratePpm ?? 0) / 1_000_000 / 12
        var rest = Double(remaining), total = 0.0
        for _ in 0..<months {
            let interest = rest * r
            total += interest
            rest = max(rest + interest - Double(monthly), 0)
        }
        return Int64(total.rounded())
    }
}

extension AppModel {
    /// Loads everything the start page needs; nil when the vault is locked.
    func loadHomeData(now: Date = Date()) async -> HomeData? {
        let accounts = currentFilter.accountIds
        let calendar = Calendar.current
        let today = AnalysisRange.iso(now, calendar)
        let c = calendar.dateComponents([.year, .month], from: now)
        let monthStart = String(format: "%04d-%02d-01", c.year!, c.month!)
        let year = c.year! - 1
        let balance = liquidBalance
        let input = await forecastInputs(accounts: accounts, days: ForecastData.horizon, now: now)
        let result = try? await vaultOffMain { vault -> HomeData in
            var d = HomeData()
            let flow = try vault.selectionFlowForTotals(accountIds: accounts, dateFrom: monthStart, dateTo: today)
            d.monthIncome = flow.incomeCents
            d.monthSpent = abs(flow.consumptionCents)
            for back in 1...6 {
                guard let first = AnalysisRange.parse(monthStart, calendar),
                      let start = calendar.date(byAdding: .month, value: -back, to: first),
                      let end = calendar.date(byAdding: .day, value: -1, to: calendar.date(byAdding: .month, value: 1, to: start) ?? start)
                else { break }
                let iso = AnalysisRange.iso(start, calendar)
                let f = try vault.selectionFlowForTotals(accountIds: accounts, dateFrom: iso, dateTo: AnalysisRange.iso(end, calendar))
                guard f.incomeCents != 0 || f.consumptionCents != 0 else { continue }
                d.recentMonths.append(HomeData.Month(id: String(iso.prefix(7)), leftCents: f.incomeCents - abs(f.consumptionCents)))
            }
            d.payments = input?.payments ?? []
            d.dailyCents = input?.dailyCents ?? 0
            d.forecast = ForecastData.points(balance: balance, today: today, days: ForecastData.horizon, payments: d.payments,
                                             dailyCents: d.dailyCents)
            d.budgets = try vault.listCategoriesFilteredAmount(
                dateFrom: monthStart, dateTo: today, accountIds: accounts, checked: nil, direction: .expense,
                amountMinCents: nil, amountMaxCents: nil, tagIds: [], untaggedOnly: false
            ).compactMap { cat in
                guard let b = cat.budgetCents, b > 0 else { return nil }
                return HomeData.Budget(id: cat.id, name: cat.name, spentCents: abs(cat.totalCents), budgetCents: b)
            }
            d.loans = try vault.listManualLoans().map { l in
                let monthly = abs(l.status.lastPaymentCents ?? 0)
                let remaining = abs(l.status.remainingCents)
                return HomeData.Loan(id: l.accountId, name: l.setup.name, remainingCents: remaining, monthlyCents: monthly,
                                     ratePpm: l.setup.interestRatePpm,
                                     monthsLeft: HomeData.monthsToRepay(remaining: remaining, monthly: monthly, ratePpm: l.setup.interestRatePpm))
            }
            d.lastYear = year
            let last = try vault.selectionFlowForTotals(accountIds: accounts, dateFrom: "\(year)-01-01", dateTo: "\(year)-12-31")
            d.lastYearIncome = last.incomeCents
            d.lastYearSpent = abs(last.consumptionCents)
            d.yearBeforeSpent = abs(try vault.selectionFlowForTotals(accountIds: accounts, dateFrom: "\(year - 1)-01-01",
                                                                   dateTo: "\(year - 1)-12-31").consumptionCents)
            return d
        }
        return result ?? nil
    }
}
