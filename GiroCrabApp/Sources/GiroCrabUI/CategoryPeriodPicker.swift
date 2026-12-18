import SwiftUI
import GiroCrabCore

/// Window of a category's period sign (M, Q, J, G, V) in the sidebar: sets the period without opening the category.
struct CategoryPeriodPicker: View {
    @Environment(AppModel.self) private var model
    let category: GiroCrabCore.Category

    /// Monat, Quartal, Jahr, Gesamt: the current ones.
    static var choices: [Period] {
        let menu = Period.menu()
        return [menu[2][0], menu[3][0], menu[4][0], .all]
    }

    private static func name(_ tag: CategoryPeriodTag) -> String {
        switch tag.letter {
        case String(localized: "M"): String(localized: "Monat")
        case String(localized: "Q"): String(localized: "Quartal")
        case String(localized: "J"): String(localized: "Jahr")
        default: String(localized: "Gesamt")
        }
    }

    /// The letter of the sign is bold, so the window explains it.
    private func title(_ period: Period) -> Text {
        title(Self.name(.period(period)))
    }

    private func title(_ name: String) -> Text {
        Text(verbatim: String(name.prefix(1))).bold() + Text(verbatim: String(name.dropFirst()))
    }

    var body: some View {
        let varied = model.categoryPeriodTags[category.id] == .different
        let current = model.sidebarPeriod(of: category.id)
        VStack(alignment: .leading, spacing: 2) {
            if varied {
                VStack(alignment: .leading, spacing: 2) {
                    title(String(localized: "Verschieden"))
                    Text("Jede Unterkategorie zählt in ihrem eigenen Zeitraum.")
                        .appFont(.caption).foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 10).padding(.vertical, 4)
                Divider().padding(.vertical, 2)
            }
            ForEach(Self.choices) { period in
                DwellRow(title: title(period), chosen: !varied && period == current) {
                    model.choosePeriod(period, for: category.id)
                }
            }
            if model.hasSubcategories(category.id) {
                Divider().padding(.vertical, 2)
                let forced = model.forcesPeriodOnSubcategories(category.id)
                toggle("Für alle Unterkategorien", isOn: Binding(
                    get: { forced },
                    set: { model.setForcesPeriodOnSubcategories($0, for: category.id) }))
                    .tint(Theme.signal) // the same colour as the sign then
                if forced {
                    Text("Zurückschieben: Jede hat wieder ihren eigenen Zeitraum.")
                        .appFont(.caption).foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 10).padding(.bottom, 4)
                }
            }
            if model.offersOpeningBalance(category) {
                Divider().padding(.vertical, 2)
                toggle("Mit Anfangsbestand", isOn: Binding(
                    get: { model.countsOpeningBalance(category.id) },
                    set: { model.setCountsOpeningBalance($0, for: category.id) }))
                    .help("Zählt den Kontostand zu Beginn des Zeitraums als Einnahme mit.")
                openingSum
            }
        }
        .padding(6)
        .frame(width: 236)
    }

    /// „Stand 1. Januar + Einnahmen = Zusammen“, so the sum in the sidebar explains itself.
    @ViewBuilder private var openingSum: some View {
        if model.countsOpeningBalance(category.id), let sum = model.categoryOwnPeriodSums[category.id],
           let opening = sum.opening, let from = DateText.parseISODay(opening.from) {
            VStack(spacing: 3) {
                sumRow(Text("Stand \(from.formatted(.dateTime.day().month(.wide)))"), opening.cents)
                sumRow(Text(category.name), sum.cents - opening.cents, redaction: .labels)
                Divider()
                sumRow(Text("Zusammen").fontWeight(.semibold), sum.cents).foregroundStyle(Theme.text)
            }
            .appFont(.caption, monospacedDigit: true).foregroundStyle(Theme.secondary)
            .padding(.horizontal, 10).padding(.bottom, 4)
        } else if model.countsOpeningBalance(category.id), model.sidebarPeriod(of: category.id) == .all {
            Text("Bei „Gesamt“ gibt es keinen Stand davor.")
                .appFont(.caption).foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 10).padding(.bottom, 4)
        }
    }

    private func sumRow(_ title: Text, _ cents: Int64, redaction: ReportRedaction = []) -> some View {
        HStack(spacing: 8) {
            title.lineLimit(1).sensitive(redaction)
            Spacer(minLength: 8)
            Text(Money.format(cents, currency: model.categorySumCurrency)).fixedSize().sensitive(.amounts)
        }
    }

    private func toggle(_ title: LocalizedStringKey, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) { Text(title).frame(maxWidth: .infinity, alignment: .leading) }
            .toggleStyle(.switch).controlSize(.mini)
            .padding(.horizontal, 10).frame(minHeight: 28)
    }
}
