import SwiftUI
import Charts

/// „Darlehen durchspielen“: what a special repayment or a higher rate changes – remaining debt over
/// time, interest saved, earlier end. Only arithmetic, nothing is stored (docs/DARLEHEN_UI.md).
enum LoanPlan {
    struct Point: Identifiable, Equatable {
        let month: Int
        let cents: Int64
        let planned: Bool
        var id: String { "\(month)\(planned)" }
    }

    /// Remaining debt month by month until it is repaid (at most 50 years); the special repayment
    /// is paid at once.
    static func curve(remaining: Int64, monthly: Int64, ratePpm: Int64?, special: Int64 = 0, planned: Bool) -> [Point] {
        let r = Double(ratePpm ?? 0) / 1_000_000 / 12
        var rest = Double(max(remaining - special, 0))
        var points = [Point(month: 0, cents: Int64(rest.rounded()), planned: planned)]
        var m = 0
        while rest > 0.5, m < 600, monthly > 0 {
            rest = max(rest + rest * r - Double(monthly), 0)
            m += 1
            points.append(Point(month: m, cents: Int64(rest.rounded()), planned: planned))
            if rest * r >= Double(monthly) { break }
        }
        return points
    }
}

struct LoanPlannerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let loan: HomeData.Loan
    @State private var special: Double = 0
    @State private var monthly: Double = 0
    @State private var rate: Double = 0

    private var specialCents: Int64 { Int64((special * 100).rounded()) }
    private var monthlyCents: Int64 { Int64((monthly * 100).rounded()) }
    private var ratePpm: Int64 { Int64((rate * 10_000).rounded()) }

    var body: some View {
        let nowMonths = HomeData.monthsToRepay(remaining: loan.remainingCents, monthly: loan.monthlyCents, ratePpm: ratePpm)
        let nowInterest = HomeData.interestToRepay(remaining: loan.remainingCents, monthly: loan.monthlyCents, ratePpm: ratePpm)
        let rest = max(loan.remainingCents - specialCents, 0)
        let newMonths = HomeData.monthsToRepay(remaining: rest, monthly: monthlyCents, ratePpm: ratePpm)
        let newInterest = HomeData.interestToRepay(remaining: rest, monthly: monthlyCents, ratePpm: ratePpm)
        VStack(alignment: .leading, spacing: 14) {
            Text("Darlehen durchspielen").appFont(.title2, weight: .semibold)
            Text(loan.name).appFont(.callout).foregroundStyle(Theme.secondary).sensitive()
            Form {
                LabeledContent("Restschuld heute") { Text(Money.format(-loan.remainingCents)).sensitive(.amounts) }
                LabeledContent("Rate bisher") { Text(Money.format(loan.monthlyCents)).sensitive(.amounts) }
                TextField("Zinssatz (% pro Jahr)", value: $rate, format: .number.precision(.fractionLength(0...3)))
                TextField("Sondertilgung (€, einmalig jetzt)", value: $special, format: .number.precision(.fractionLength(0...2)))
                TextField("Neue Rate (€ pro Monat)", value: $monthly, format: .number.precision(.fractionLength(0...2)))
            }
            .formStyle(.grouped)
            .frame(height: 230)
            HStack(alignment: .top, spacing: 24) {
                result(String(localized: "Bisher"), months: nowMonths, interest: nowInterest)
                result(String(localized: "Mit Änderung"), months: newMonths, interest: newInterest)
                if let a = nowInterest, let b = newInterest, let m1 = nowMonths, let m2 = newMonths {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Ersparnis").appFont(.headline)
                        Text("\(Money.format(a - b)) Zinsen").appFont(.title3, weight: .semibold, monospacedDigit: true)
                            .foregroundStyle(a - b > 0 ? Theme.inflow : Theme.secondary).sensitive(.amounts)
                        Text(m1 - m2 > 0 ? String(localized: "\(m1 - m2) Monate früher fertig") : String(localized: "kein früheres Ende"))
                            .appFont(.callout).foregroundStyle(Theme.secondary)
                    }
                }
            }
            Chart {
                ForEach(LoanPlan.curve(remaining: loan.remainingCents, monthly: loan.monthlyCents, ratePpm: ratePpm, planned: false)) { p in
                    LineMark(x: .value("Monat", p.month), y: .value("€", Double(p.cents) / 100), series: .value("Art", "bisher"))
                        .foregroundStyle(Theme.tertiary)
                }
                ForEach(LoanPlan.curve(remaining: loan.remainingCents, monthly: monthlyCents, ratePpm: ratePpm, special: specialCents, planned: true)) { p in
                    LineMark(x: .value("Monat", p.month), y: .value("€", Double(p.cents) / 100), series: .value("Art", "neu"))
                        .foregroundStyle(Theme.accent)
                }
            }
            .chartXAxisLabel("Monate ab heute")
            .sensitive(.amounts)
            .frame(height: 160)
            Text("Nur eine Rechnung mit gleichbleibendem Zinssatz. Ob und wie viel du sondertilgen darfst, steht in deinem Darlehensvertrag.")
                .appFont(.caption).foregroundStyle(Theme.tertiary)
            HStack { Spacer(); Button("Fertig") { dismiss() }.keyboardShortcut(.defaultAction) }
        }
        .padding(20)
        .frame(width: 620)
        .onAppear {
            monthly = Double(loan.monthlyCents) / 100
            rate = Double(loan.ratePpm ?? 0) / 10_000
        }
    }

    private func result(_ title: String, months: Int?, interest: Int64?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).appFont(.headline)
            if let months, let end = Calendar.current.date(byAdding: .month, value: months, to: Date()) {
                Text("fertig \(end.formatted(.dateTime.month(.wide).year()))").appFont(.callout)
                Text("noch \(Money.format(interest ?? 0)) Zinsen").appFont(.callout, monospacedDigit: true)
                    .foregroundStyle(Theme.secondary).sensitive(.amounts)
            } else {
                Text("Die Rate deckt die Zinsen nicht.").appFont(.callout).foregroundStyle(Theme.warning)
            }
        }
    }
}
