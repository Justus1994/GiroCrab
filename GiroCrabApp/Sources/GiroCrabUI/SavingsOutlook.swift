import SwiftUI
import Charts
import GiroCrabCore

/// Savings outlook of "Sparpläne & Perks" (docs/SPARPLAENE_UI.md): what the plans could grow to
/// with an assumed yearly return, and the savings rate per month. An assumption, never a promise.
enum SavingsProjection {
    struct Year: Identifiable, Equatable {
        let year: Int
        /// Value with the assumed return (cents).
        let value: Int64
        /// Start value plus what was paid in (cents).
        let paidIn: Int64
        var id: Int { year }
    }

    /// Year 0 … `years`: monthly payments at the end of each month, monthly compounding of
    /// `yearlyPercent`. `start` is today's value of the depots.
    static func years(start: Int64, monthly: Int64, yearlyPercent: Double, years: Int) -> [Year] {
        let r = yearlyPercent / 100 / 12
        var value = Double(start)
        var paid = Double(start)
        var out = [Year(year: 0, value: start, paidIn: start)]
        for y in 1...max(1, years) {
            for _ in 0..<12 {
                value = value * (1 + r) + Double(monthly)
                paid += Double(monthly)
            }
            out.append(Year(year: y, value: Int64(value.rounded()), paidIn: Int64(paid.rounded())))
        }
        return out
    }

    /// Invested share of the income in percent; nil without income.
    static func savingsRate(_ flow: MonthFlow) -> Double? {
        guard flow.incomeCents > 0 else { return nil }
        return Double(flow.investmentCents) / Double(flow.incomeCents) * 100
    }
}

/// "Blick in die Zukunft" and "Sparquote" side by side under the plan grid.
struct SavingsOutlookCards: View {
    @Environment(AppModel.self) private var model
    let dashboard: InvestmentDashboard
    @AppStorage("savings.returnPercent") private var returnPercent = 5.0
    @AppStorage("savings.years") private var years = 20.0
    @State private var monthlyEuros: Double?

    private var depotValue: Int64 {
        model.allAccounts.filter { $0.kind == .brokerage && $0.currency == "EUR" && !model.isTangible($0.id) }.reduce(0) { $0 + $1.balanceCents }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            projection.frame(maxWidth: .infinity)
            rate.frame(maxWidth: .infinity)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var projection: some View {
        let monthly = Int64((monthlyEuros ?? Double(dashboard.totalMonthlyCents) / 100) * 100)
        let points = SavingsProjection.years(start: depotValue, monthly: monthly, yearlyPercent: returnPercent, years: Int(years))
        let end = points.last
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Blick in die Zukunft").appFont(.subheadline, weight: .semibold)
                Spacer()
                Text("Annahme, keine Garantie").appFont(.caption).foregroundStyle(Theme.tertiary)
            }
            if let end {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(Money.format(end.value)).appFont(.title3, weight: .semibold, monospacedDigit: true)
                        .foregroundStyle(Theme.invest).sensitive(.amounts)
                    Text("in \(Int(years)) Jahren · eingezahlt \(Money.format(end.paidIn))")
                        .appFont(.caption).foregroundStyle(Theme.secondary).sensitive(.amounts)
                }
            }
            Chart(points) { p in
                AreaMark(x: .value("Jahr", p.year), y: .value("Wert", Double(p.value) / 100))
                    .foregroundStyle(Theme.chartAreaFill)
                LineMark(x: .value("Jahr", p.year), y: .value("Wert", Double(p.value) / 100), series: .value("Art", "Wert"))
                    .foregroundStyle(Theme.invest)
                    .lineStyle(StrokeStyle(lineWidth: 2, dash: [5, 4]))
                LineMark(x: .value("Jahr", p.year), y: .value("Eingezahlt", Double(p.paidIn) / 100), series: .value("Art", "Eingezahlt"))
                    .foregroundStyle(Theme.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1.5))
            }
            .chartYAxis {
                AxisMarks(position: .leading) { v in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3])).foregroundStyle(Theme.border)
                    AxisValueLabel {
                        if let d = v.as(Double.self) { Text(d, format: .number.notation(.compactName)).appFont(.caption2).fixedSize().sensitive(.amounts) }
                    }
                }
            }
            .chartXAxis {
                AxisMarks { v in
                    AxisValueLabel { if let y = v.as(Int.self) { Text(y == 0 ? String(localized: "heute") : String(localized: "\(y) J.")).appFont(.caption2) } }
                }
            }
            .frame(height: 130)
            slider(String(localized: "Rendite p. a."), value: $returnPercent, range: 0...10, step: 0.5,
                   text: "\(returnPercent.formatted(.number.precision(.fractionLength(1)))) %")
            slider(String(localized: "Sparrate"), value: Binding(get: { monthlyEuros ?? Double(dashboard.totalMonthlyCents) / 100 },
                                                                 set: { monthlyEuros = $0 }),
                   range: 0...max(3000, Double(dashboard.totalMonthlyCents) / 100 * 2), step: 25,
                   text: Money.format(monthly))
            slider(String(localized: "Jahre"), value: $years, range: 1...40, step: 1, text: "\(Int(years))")
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.border))
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double, text: String) -> some View {
        HStack(spacing: 10) {
            Text(title).appFont(.caption).foregroundStyle(Theme.secondary).frame(width: 90, alignment: .leading)
            // no `step:` (it draws a tick per step); the value is rounded instead
            Slider(value: Binding(get: { value.wrappedValue },
                                  set: { value.wrappedValue = ($0 / step).rounded() * step }),
                   in: range).controlSize(.small)
            Text(verbatim: text).appFont(.caption, weight: .semibold, monospacedDigit: true).frame(width: 80, alignment: .trailing)
                .sensitive(.amounts)
        }
    }

    private var rate: some View {
        let months = dashboard.monthly.suffix(12)
        let last = months.last.flatMap(SavingsProjection.savingsRate)
        return VStack(alignment: .leading, spacing: 8) {
            Text("Sparquote").appFont(.subheadline, weight: .semibold)
            Text("Anteil der Einnahmen, der investiert wird").appFont(.caption).foregroundStyle(Theme.secondary)
            if let last {
                Text(verbatim: "\(last.formatted(.number.precision(.fractionLength(0)))) %")
                    .appFont(.title3, weight: .semibold, monospacedDigit: true)
                    .sensitive(.amounts)
            }
            Chart(Array(months), id: \.month) { m in
                BarMark(x: .value("Monat", DateText.monthLabel(m.month)), y: .value("Quote", SavingsProjection.savingsRate(m) ?? 0))
                    .foregroundStyle(m.month == months.last?.month ? Theme.invest : Theme.secondary.opacity(0.25))
                    .cornerRadius(3)
            }
            .chartYAxis {
                AxisMarks(position: .leading) { v in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3])).foregroundStyle(Theme.border)
                    AxisValueLabel { if let d = v.as(Double.self) { Text("\(Int(d)) %").appFont(.caption2).fixedSize() } }
                }
            }
            .chartXAxis { AxisMarks { v in AxisValueLabel { Text(verbatim: v.as(String.self) ?? "").appFont(.caption2).fixedSize() } } }
            .frame(height: 150)
            .sensitive(.amounts)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.border))
    }
}
