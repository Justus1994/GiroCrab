import SwiftUI
import GiroCrabCore

/// „Notfallmappe“ (if something happens to me): every account, depot, loan, contract and standing order
/// plus free notes for partner and family, as a printable PDF (docs/NOTFALLMAPPE_UI.md).
enum EmergencyFolder {
    /// When the folder was last saved (ISO day, not personal).
    static let updatedKey = "emergency.updated"
    /// The free notes (contacts, where documents are) live encrypted in the vault.
    static let notesKey = "emergency.notes"

    struct Row: Equatable, Identifiable {
        let title: String
        let detail: String
        var amount: String = ""
        var id: String { title + detail + amount }
    }

    struct Section: Equatable, Identifiable {
        let title: String
        let rows: [Row]
        var id: String { title }
    }

    /// Older than a year (or never saved): the tile asks to update it.
    static func isDue(_ updated: String, today: Date = Date()) -> Bool {
        guard let d = DateText.parseISODay(updated) else { return true }
        return (Calendar.current.dateComponents([.day], from: d, to: today).day ?? 0) >= 365
    }

    static func updatedText(_ updated: String, today: Date = Date()) -> String {
        guard let d = DateText.parseISODay(updated) else { return String(localized: "Noch nicht angelegt") }
        let months = Calendar.current.dateComponents([.month], from: d, to: today).month ?? 0
        switch months {
        case ..<1: return String(localized: "Zuletzt aktualisiert diesen Monat")
        case 1: return String(localized: "Zuletzt aktualisiert vor einem Monat")
        default: return String(localized: "Zuletzt aktualisiert vor \(months) Monaten")
        }
    }

    static func rhythm(unit: String, interval: Int) -> String {
        if unit == "W" { return interval <= 1 ? String(localized: "wöchentlich") : String(localized: "alle \(interval) Wochen") }
        switch interval {
        case ...1: return String(localized: "monatlich")
        case 3: return String(localized: "vierteljährlich")
        case 6: return String(localized: "halbjährlich")
        case 12: return String(localized: "jährlich")
        default: return String(localized: "alle \(interval) Monate")
        }
    }

    /// The sections from what GiroCrab knows; empty sections are left out.
    static func sections(accounts: [Account], subscriptions: [SubscriptionItem], orders: [StandingOrderInfo]) -> [Section] {
        let open = accounts.filter { $0.archivedUnix == nil }
        func rows(_ bucket: WealthBucket) -> [Row] {
            open.filter { WealthBucket.bucket(for: $0) == bucket }.map { a in
                let ids = [a.iban.isEmpty ? a.accountNumber : BatchRow.grouped(a.iban), a.owner].filter { !$0.isEmpty }
                return Row(title: a.bankName.isEmpty ? a.name : "\(a.name) · \(a.bankName)",
                           detail: ids.joined(separator: " · "),
                           amount: Money.format(a.balanceCents, currency: a.currency))
            }
        }
        let contracts = subscriptions.map { s in
            var detail = [s.interval.label]
            if let end = s.details.contractEnd { detail.append(String(localized: "Laufzeit bis \(DateText.medium(end))")) }
            if let n = s.details.noticeValue { detail.append(String(localized: "Kündigungsfrist \(n) \(s.details.noticeUnit.title)")) }
            if !s.details.note.isEmpty { detail.append(s.details.note) }
            return Row(title: s.name, detail: detail.joined(separator: " · "), amount: Money.format(s.amountCents, currency: s.currency))
        }
        let standing = orders.map { o in
            Row(title: o.recipientName,
                detail: [rhythm(unit: o.timeUnit, interval: Int(o.interval)), o.accountName, o.purpose].filter { !$0.isEmpty }.joined(separator: " · "),
                amount: Money.format(-abs(o.amountCents)))
        }
        return [
            Section(title: String(localized: "Konten"), rows: rows(.cash)),
            Section(title: String(localized: "Depots"), rows: rows(.securities)),
            Section(title: String(localized: "Sachwerte"), rows: rows(.tangibles)),
            Section(title: String(localized: "Kredite und Karten"), rows: rows(.liabilities)),
            Section(title: String(localized: "Verträge und Versicherungen"), rows: contracts),
            Section(title: String(localized: "Daueraufträge"), rows: standing),
        ].filter { !$0.rows.isEmpty }
    }

    /// Splits the sections into pages of at most `perPage` lines (a section title counts as one line).
    static func pages(_ sections: [Section], perPage: Int) -> [[Section]] {
        var pages: [[Section]] = [[]], used = 0
        for s in sections {
            var rest = s.rows[...]
            var continued = false
            while !rest.isEmpty {
                if used + 2 > perPage { pages.append([]); used = 0 }
                let take = min(rest.count, perPage - used - 1)
                let title = continued ? String(localized: "\(s.title) (Fortsetzung)") : s.title
                pages[pages.count - 1].append(Section(title: title, rows: Array(rest.prefix(take))))
                used += take + 1
                rest = rest.dropFirst(take)
                continued = true
            }
        }
        return pages.filter { !$0.isEmpty }
    }
}

/// First page: what this is, the notes, room to sign.
struct EmergencyFolderCover: View {
    let notes: String
    let date: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Notfallmappe").font(.system(size: 26, weight: .bold))
            Text("Stand: \(date)").font(.system(size: 11)).foregroundStyle(.secondary)
            Text("Diese Mappe listet meine Konten, Depots, Kredite, Verträge und Daueraufträge, damit meine Angehörigen im Notfall den Überblick haben. Sie enthält keine PINs oder Passwörter.")
                .font(.system(size: 11))
            Text("Ansprechpartner und Hinweise").font(.system(size: 14, weight: .semibold)).padding(.top, 8)
            Text(notes.isEmpty ? String(localized: "(keine Hinweise eingetragen)") : notes)
                .font(.system(size: 11))
            Spacer()
            HStack(spacing: 40) {
                VStack(alignment: .leading) { Divider(); Text("Ort, Datum").font(.system(size: 9)) }
                VStack(alignment: .leading) { Divider(); Text("Unterschrift").font(.system(size: 9)) }
            }
        }
        .padding(48)
        .frame(width: FinanceReportPage.size.width, height: FinanceReportPage.size.height, alignment: .topLeading)
        .foregroundStyle(.black)
        .background(Color.white)
    }
}

struct EmergencyFolderPage: View {
    let sections: [EmergencyFolder.Section]
    let number: Int
    let date: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(sections) { s in
                Text(s.title).font(.system(size: 14, weight: .semibold)).padding(.top, 4)
                ForEach(s.rows) { r in
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(r.title).font(.system(size: 10.5, weight: .medium))
                            if !r.detail.isEmpty { Text(r.detail).font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(1) }
                        }
                        Spacer()
                        Text(r.amount).font(.system(size: 10.5).monospacedDigit())
                    }
                }
            }
            Spacer()
            HStack {
                Text("Notfallmappe · Stand \(date)")
                Spacer()
                Text("Seite \(number)")
            }
            .font(.system(size: 8)).foregroundStyle(.secondary)
        }
        .padding(48)
        .frame(width: FinanceReportPage.size.width, height: FinanceReportPage.size.height, alignment: .topLeading)
        .foregroundStyle(.black)
        .background(Color.white)
    }
}

extension PDFPage {
    /// Several A4 pages in one PDF.
    @MainActor
    static func data(pages: [AnyView], size: CGSize) -> Data? {
        let data = NSMutableData()
        var box = CGRect(origin: .zero, size: size)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &box, nil) else { return nil }
        for page in pages {
            ImageRenderer(content: page).render { _, draw in
                context.beginPDFPage(nil)
                draw(context)
                context.endPDFPage()
            }
        }
        context.closePDF()
        return data as Data
    }
}
