import SwiftUI
import GiroCrabCore

/// The expected balance of the coming days: today's balance plus the recurring payments
/// (`recurring_month`) not booked yet, minus the average everyday spending, day by day; with a band
/// that widens with the distance (docs/PROGNOSE_UI.md).
enum ForecastData {
    struct Point: Identifiable, Equatable {
        let day: String
        let cents: Int64
        /// The band around the expectation (equal to `cents` without everyday spending).
        var lowCents: Int64? = nil
        var highCents: Int64? = nil
        var id: String { day }
    }

    /// Share of the everyday spending up to a day that the band spreads to each side: spending
    /// varies from month to month, so a day further out is less certain.
    static let bandShare = 0.3

    struct Payment: Equatable {
        let day: String
        let cents: Int64
        let name: String
    }

    /// One point per day from `today` (the current balance) to `today + days`; a payment changes
    /// the balance on its day. Payments before today or after the horizon are left out; payments
    /// that are overdue but not booked count on today.
    /// `dailyCents` (negative) is the everyday spending of a day, taken off from tomorrow on.
    static func points(balance: Int64, today: String, days: Int, payments: [Payment], dailyCents: Int64 = 0,
                       calendar: Calendar = .current) -> [Point] {
        guard let start = AnalysisRange.parse(today, calendar) else { return [] }
        var byDay: [String: Int64] = [:]
        let last = AnalysisRange.iso(calendar.date(byAdding: .day, value: days, to: start)!, calendar)
        for p in payments where p.day <= last {
            byDay[max(p.day, today), default: 0] += p.cents
        }
        var running = balance
        return (0...days).map { offset in
            let day = AnalysisRange.iso(calendar.date(byAdding: .day, value: offset, to: start)!, calendar)
            running += byDay[day] ?? 0
            if offset > 0 { running += dailyCents }
            let spread = Int64((Double(abs(dailyCents)) * Double(offset) * bandShare).rounded())
            // without everyday spending there is nothing uncertain to show
            guard dailyCents != 0 else { return Point(day: day, cents: running) }
            return Point(day: day, cents: running, lowCents: running - spread, highCents: running + spread)
        }
    }

    /// The lowest expected balance (first day when equal); nil without points.
    static func lowest(_ points: [Point]) -> Point? {
        points.min { $0.cents < $1.cents }
    }
}

extension AnalysisRange {
    static func parse(_ iso: String, _ calendar: Calendar) -> Date? {
        let p = iso.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }
}

extension ForecastData {
    /// Days the forecast reaches ahead by default (start page tiles).
    static let horizon = 90
    /// The reach the user can choose for the header chart.
    static let horizons = [30, 60, 90, 180]
    static let horizonKey = "headerChart.forecastDays"
    static let bandKey = "headerChart.forecastBand"
    static let lowestKey = "headerChart.forecastLowest"
    /// Share of the chart width the forecast takes (0 = its true length).
    static let shareKey = "headerChart.forecastShare"

    /// Everyday spending per day (negative): the consumption bookings of `window` days that are
    /// not recurring payments (those are in the forecast on their own day), spread evenly.
    static func dailySpending(_ bookings: [(amountCents: Int64, flow: FlowKind, id: Int64)], fixedIDs: Set<Int64>, window: Int) -> Int64 {
        guard window > 0 else { return 0 }
        let variable = bookings.filter { $0.flow == .consumption && $0.amountCents < 0 && !fixedIDs.contains($0.id) }
            .reduce(Int64(0)) { $0 - $1.amountCents }
        return -Int64((Double(variable) / Double(window)).rounded())
    }
    /// Switch of the header chart: the forecast as a dashed continuation of the balance line.
    static let headerKey = "headerChart.forecast"
}

extension AppModel {
    /// What the forecast is built from: the payments of `accounts` not booked yet (until `days`
    /// ahead) and the average everyday spending per day of the last 90 days.
    func forecastInputs(accounts: [Int64], days: Int, now: Date = Date()) async -> (payments: [ForecastData.Payment], dailyCents: Int64)? {
        let calendar = Calendar.current
        let window = 90
        let from = AnalysisRange.iso(calendar.date(byAdding: .day, value: -window, to: now)!, calendar)
        let to = AnalysisRange.iso(calendar.date(byAdding: .day, value: -1, to: now)!, calendar)
        let ahead = days / 28 + 2
        let months = (0..<ahead).map { calendar.dateComponents([.year, .month], from: calendar.date(byAdding: .month, value: $0, to: now)!) }
        let past = (1...4).map { calendar.dateComponents([.year, .month], from: calendar.date(byAdding: .month, value: -$0, to: now)!) }
        let current = calendar.dateComponents([.year, .month], from: now)
        let result = try? await vaultOffMain { vault -> ([ForecastData.Payment], Int64) in
            func items(_ c: DateComponents) throws -> [RecurringMonthItem] {
                try vault.recurringMonth(accountIds: accounts, year: Int32(c.year!), month: UInt32(c.month!)).items
            }
            let payments = try months.flatMap { c in
                try items(c).filter { !$0.booked }.map { ForecastData.Payment(day: $0.dueDate, cents: $0.amountCents, name: $0.series.name) }
            }
            // recurring payments of the window: in the forecast on their own day, so not in the average
            let fixedIDs = Set(try ([current] + past).flatMap { try items($0) }.compactMap(\.bookingId))
            // the window's outgoing bookings (about 90 days: a few hundred rows, enriched once per load)
            let rows = try vault.listTransactions(filter: BookingFilter(
                accountIds: accounts, categoryId: nil, includeSubcategories: true, uncategorizedOnly: false,
                search: nil, dateFrom: from, dateTo: to, limit: 20_000, offset: 0, scope: .all,
                merchantKey: nil, direction: .expense, checked: nil, wholeDays: true,
                amountMinCents: nil, amountMaxCents: nil
            )).transactions
            let daily = ForecastData.dailySpending(rows.map { ($0.amountCents, $0.flow, $0.id) }, fixedIDs: fixedIDs, window: window)
            return (payments, daily)
        }
        guard let (payments, daily) = result ?? nil else { return nil }
        return (payments, daily)
    }

    /// The expected balance from today on, `days` ahead; empty when the vault is locked.
    func loadForecast(balance: Int64, accounts: [Int64], days: Int, now: Date = Date()) async -> (points: [ForecastData.Point], dailyCents: Int64) {
        guard let input = await forecastInputs(accounts: accounts, days: days, now: now) else { return ([], 0) }
        let today = AnalysisRange.iso(now, Calendar.current)
        return (ForecastData.points(balance: balance, today: today, days: days, payments: input.payments, dailyCents: input.dailyCents),
                input.dailyCents)
    }
}
