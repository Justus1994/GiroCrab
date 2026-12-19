import Foundation
import GiroCrabCore

extension AppModel {
    /// `--demo-year` (with `--demo-small`): a whole year of everyday bookings on two current accounts kept by hand,
    /// so that the Haushaltsbuch has twelve months to show. Every name and amount is made up.
    func fillDemoYear() {
        guard demoActive, let vault else { return }
        let old = allAccounts.filter { ["Girokonto", "Girokonto Erika"].contains($0.name) }
        let groups = Dictionary(old.map { ($0.name, $0.userGroupUuid) }, uniquingKeysWith: { a, _ in a })
        for a in old {
            try? vault.setAccountArchived(accountId: a.id, archived: true)
            try? vault.deleteAccount(accountId: a.id)
        }
        guard let anton = try? vault.createOfflineAccount(name: "Girokonto", kind: .checking, currency: "EUR", openingCents: 210_000),
              let erika = try? vault.createOfflineAccount(name: "Girokonto Erika", kind: .checking, currency: "EUR", openingCents: 95_000) else { return }
        for (id, name) in [(anton, "Girokonto"), (erika, "Girokonto Erika")] {
            if let group = groups[name] ?? nil { try? vault.moveAccountToGroup(accountId: id, groupUuid: group, index: 0) }
        }
        let categories = (try? vault.listCategories(dateFrom: nil, dateTo: nil)) ?? []
        func category(_ main: String, _ sub: String) -> Int64? {
            let top = categories.first { $0.name == main }
            return (categories.first { $0.parentId == top?.id && $0.name == sub } ?? top)?.id
        }
        let today = DateText.iso(Date()), year = String(today.prefix(4))
        func add(_ account: Int64, _ month: Int, _ day: Int, _ euros: Double, _ payee: String, _ purpose: String, _ main: String, _ sub: String) {
            let date = "\(year)-" + String(format: "%02d-%02d", month, day)
            guard date <= today, euros != 0 else { return }
            _ = try? vault.saveManualBooking(accountId: account, bookingId: nil, setup: ManualBookingSetup(
                bookingDate: date, amountCents: Int64((euros * 100).rounded()), counterparty: payee, purpose: purpose, categoryId: category(main, sub), note: ""))
        }
        let food = [212.4, 198.1, 231.7, 219.3, 240.8, 226.2, 251.9, 268.4, 230.6, 214.9, 227.3, 298.5]
        let fuel = [61.2, 48.9, 70.4, 78.3, 66.1, 84.7, 156.2, 92.5, 69.8, 58.4, 63.9, 55.1]
        let shopping = [42.9, 88.5, 51.2, 64.0, 38.7, 71.3, 55.9, 46.2, 94.8, 52.4, 118.6, 189.9]
        let leisure = [35.0, 32.5, 46.8, 58.0, 44.2, 66.9, 289.0, 98.5, 42.0, 38.4, 45.6, 74.9]
        let repair = [0, 0, 0, 0, 0, 0, 0, 0, 214.0, 0, 0, 0]
        for m in 1...12 {
            let i = m - 1
            add(anton, m, 1, m > 10 ? 2950 : 2850, "Musterwerk GmbH", "Gehalt", "1.1 Einnahmen", "Gehalt")
            add(anton, m, 2, m > 6 ? -740 : -695, "Hausverwaltung Nord", "Miete Anteil", "Wohnen & Energie", "Miete")
            add(erika, m, 2, -350, "Hausverwaltung Nord", "Miete Anteil", "Wohnen & Energie", "Miete")
            add(anton, m, 28, -1400, "Anton Muster", "Übertrag aufs Tagesgeld", "1.3 Umbuchungen", "")
            add(erika, m, 28, -600, "Erika Muster", "Übertrag aufs Urlaubskonto", "1.3 Umbuchungen", "")
            add(erika, m, 4, -95, "Stadtwerke Musterstadt", "Strom Abschlag", "Wohnen & Energie", "Strom & Gas")
            add(erika, m, 5, -39.9, "Musternetz", "Internet", "Wohnen & Energie", "Internet & Telefon")
            add(anton, m, 6, -49, "Verkehrsverbund", "Deutschlandticket Abo", "Mobilität", "ÖPNV & Bahn")
            add(anton, m, 10, -239, "Autobank Muster", "Rate Autokredit", "Kredite & Darlehen", "Autokredit")
            add(anton, m, 12, -food[i] * 0.45, "Frischemarkt", "Einkauf", "Lebensmittel", "Supermarkt")
            add(anton, m, 17, -fuel[i], "Tankpunkt", "Tanken", "Mobilität", "Tanken")
            add(anton, m, 18, -shopping[i] * 0.4, "Amazon", "Bestellung", "Einkaufen", "Online-Shopping")
            add(anton, m, 22, -leisure[i] * 0.5, "Kino am Markt", "Kinokarten", "Freizeit", "Kultur")
            add(anton, m, 23, -repair[i], "Autowerkstatt Schulz", "Reparatur", "Mobilität", "Auto")
            if m % 3 == 0 { add(erika, m, 3, -81.8, "Musterversicherung", "Haftpflicht und Hausrat", "Versicherungen", "Haftpflicht") }
            if m == 1 { add(anton, m, 8, -268, "Musterversicherung", "Kfz-Versicherung", "Versicherungen", "Kfz") }
            if m == 4 { add(anton, m, 14, 100, "Oma Muster", "Geldgeschenk", "1.1 Einnahmen", "Geldgeschenke") }
            add(erika, m, 1, m > 8 ? 1640 : 0, "Beispiel & Co. KG", "Gehalt", "1.1 Einnahmen", "Gehalt")
            add(erika, m, 3, m > 8 ? 0 : 1180, "Landeskasse", "Elterngeld", "1.1 Einnahmen", "Sonstige Einnahmen")
            add(erika, m, 9, 259, "Familienkasse", "Kindergeld", "1.1 Einnahmen", "Sonstige Einnahmen")
            add(erika, m, 5, -12.9, "Musterfunk", "Mobilfunk", "Wohnen & Energie", "Internet & Telefon")
            add(erika, m, 8, -food[i] * 0.6, "Frischemarkt", "Einkauf", "Lebensmittel", "Supermarkt")
            add(erika, m, 15, -food[i] * 0.5, "Biomarkt Grün", "Einkauf", "Lebensmittel", "Supermarkt")
            add(erika, m, 16, -shopping[i], "Amazon", "Bestellung", "Einkaufen", "Online-Shopping")
            add(erika, m, 14, -leisure[i], "Freizeitbad", "Eintritt", "Freizeit", "Kultur")
            add(erika, m, 11, -6.9, "Musterbank", "Kontoführung", "Gebühren & Bargeld", "Bankgebühren")
            if m == 12 { add(erika, m, 6, 250, "Oma Muster", "Geldgeschenk", "1.1 Einnahmen", "Geldgeschenke") }
        }
        reloadAll()
    }
}
