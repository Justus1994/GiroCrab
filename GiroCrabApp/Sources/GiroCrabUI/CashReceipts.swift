import SwiftUI
import GiroCrabCore

/// Kassenzettel mit Bargeld verrechnen (docs/BELEGE_UND_POSTBOX_UI.md): a receipt dropped into GiroCrab
/// that matches no bank booking (paid in cash) can become a booking of the cash account, with the
/// total and date read from the receipt and a chosen category; the receipt is linked to it.
enum CashReceipts {
    static let enabledKey = "receipts.cashEnabled"
    static let accountKey = "receipts.cashAccount"
    static let categoryKey = "receipts.cashCategory"

    struct Parsed: Equatable {
        var totalCents: Int64
        /// `YYYY-MM-DD`; nil = not found (today is used).
        var date: String?
        /// First line that reads like a shop name.
        var merchant: String
    }

    /// Total, date and shop from the text of a receipt (PDF text layer or OCR); nil without a total.
    /// The total is the amount on a line with SUMME / GESAMT / ZU ZAHLEN / BAR / TOTAL, else the
    /// largest amount on the receipt.
    static func parse(_ text: String) -> Parsed? {
        let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let amount = try! NSRegularExpression(pattern: #"(\d{1,5}(?:\.\d{3})*,\d{2})(?!\d)"#)
        func amounts(_ s: String) -> [Int64] {
            amount.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap {
                Range($0.range(at: 1), in: s).flatMap { Money.parseCents(String(s[$0]).replacingOccurrences(of: ".", with: "")) }
            }
        }
        let keys = ["summe", "gesamt", "zu zahlen", "total", "betrag eur", "bar "]
        var total = lines.first { l in keys.contains { l.lowercased().contains($0) } && !amounts(l).isEmpty }.flatMap { amounts($0).max() }
        if total == nil { total = lines.flatMap(amounts).max() }
        guard let total, total > 0 else { return nil }
        let datePattern = try! NSRegularExpression(pattern: #"(\d{1,2})\.(\d{1,2})\.(\d{2,4})"#)
        var date: String?
        for l in lines {
            if let m = datePattern.firstMatch(in: l, range: NSRange(l.startIndex..., in: l)),
               let d = Range(m.range(at: 1), in: l), let mo = Range(m.range(at: 2), in: l), let y = Range(m.range(at: 3), in: l),
               let day = Int(l[d]), let month = Int(l[mo]), var year = Int(l[y]), (1...31).contains(day), (1...12).contains(month) {
                if year < 100 { year += 2000 }
                date = String(format: "%04d-%02d-%02d", year, month, day)
                break
            }
        }
        let merchant = lines.first { l in l.count >= 3 && l.rangeOfCharacter(from: .letters) != nil && amounts(l).isEmpty } ?? ""
        return Parsed(totalCents: total, date: date, merchant: String(merchant.prefix(60)))
    }
}

extension AppModel {
    /// The cash accounts the setting can book on.
    var cashAccounts: [Account] { allAccounts.filter { $0.kind == .cash } }

    /// After a dropped receipt found no bank booking: books it on the chosen cash account (if the
    /// setting is on and a total was read) and links the receipt. Returns the toast text, nil = nothing done.
    func bookCashReceipt(fileName: String, text: String?, pin: VaultPin) async -> String? {
        let store = AppDefaults.store
        guard store.bool(forKey: CashReceipts.enabledKey), let text, let parsed = CashReceipts.parse(text) else { return nil }
        let wanted = Int64(store.integer(forKey: CashReceipts.accountKey))
        guard let account = cashAccounts.first(where: { $0.id == wanted }) ?? cashAccounts.first else { return nil }
        let category = store.object(forKey: CashReceipts.categoryKey) as? Int
        let setup = ManualBookingSetup(bookingDate: parsed.date ?? AnalysisRange.iso(Date(), .current), amountCents: -parsed.totalCents,
                                       counterparty: parsed.merchant, purpose: String(localized: "Kassenzettel"),
                                       categoryId: category.map(Int64.init), note: "")
        do {
            try await pin.run { vault in
                let bookingID = try vault.saveManualBooking(accountId: account.id, bookingId: nil, setup: setup)
                // the receipt was just filed unlinked: link the newest copy of this file to the booking
                let docs = try vault.listAllDocuments(filter: DocumentFilter(accountId: nil, docType: nil, search: fileName,
                                                                             unlinkedOnly: true, connectionId: nil))
                if let doc = docs.filter({ $0.fileName == fileName }).max(by: { $0.createdAt < $1.createdAt }) {
                    try vault.linkDocument(docId: doc.id, bookingId: bookingID)
                }
            }
        } catch {
            showError(String(localized: "Kassenzettel konnte nicht gebucht werden"), describe(error))
            return nil
        }
        reloadAll()
        return String(localized: "Kassenzettel als Barausgabe gebucht: \(parsed.merchant) \(Money.format(-parsed.totalCents))")
    }
}

/// Einstellungen › Dokumente: "Kassenzettel mit Bargeld verrechnen".
struct CashReceiptSettings: View {
    @Environment(AppModel.self) private var model
    @AppStorage(CashReceipts.enabledKey) private var enabled = false
    @AppStorage(CashReceipts.accountKey) private var accountID = 0
    @AppStorage(CashReceipts.categoryKey) private var categoryID = 0

    var body: some View {
        Section {
            Toggle("Kassenzettel mit Bargeld verrechnen", isOn: $enabled)
            if enabled {
                Picker("Bargeld-Konto", selection: $accountID) {
                    if model.cashAccounts.isEmpty { Text("Kein Bargeld-Konto vorhanden").tag(0) }
                    ForEach(model.cashAccounts, id: \.id) { Text($0.name).tag(Int($0.id)) }
                }
                Picker("Kategorie", selection: $categoryID) {
                    Text("Keine (Regeln entscheiden)").tag(0)
                    ForEach(model.categories, id: \.id) { c in Text(verbatim: (c.depth > 0 ? "   " : "") + c.name).tag(Int(c.id)) }
                }
            }
            Text("Ein Kassenzettel, zu dem kein Kontoumsatz passt, wurde bar bezahlt: GiroCrab liest Summe, Datum und Geschäft, bucht ihn als Ausgabe auf dem Bargeld-Konto und hängt den Beleg an. Bargeld, das du am Automaten abhebst, landet dort als Einnahme – so stimmt der Bargeldbestand.")
                .appFont(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        } header: { Text("Kassenzettel").appSectionHeader() }
        .onAppear { if accountID == 0, let first = model.cashAccounts.first { accountID = Int(first.id) } }
    }
}
