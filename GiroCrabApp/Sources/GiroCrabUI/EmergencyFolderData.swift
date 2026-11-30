import Foundation
import GiroCrabCore

/// The ten registers of the emergency folder (docs/NOTFALLMAPPE_UI.md).
enum EmergencyRegister: String, Codable, CaseIterable, Identifiable {
    case persons, accounts, assets, insurance, contracts, loans, payments, home, digital, documents
    var id: String { rawValue }

    var number: Int { Self.allCases.firstIndex(of: self)! + 1 }

    var title: String {
        switch self {
        case .persons: String(localized: "Persönliches & Vertrauenspersonen")
        case .accounts: String(localized: "Konten & Karten")
        case .assets: String(localized: "Depots & Vermögen")
        case .insurance: String(localized: "Versicherungen")
        case .contracts: String(localized: "Verträge & Abos")
        case .loans: String(localized: "Kredite")
        case .payments: String(localized: "Daueraufträge")
        case .home: String(localized: "Wohnung & Immobilie")
        case .digital: String(localized: "Digitales Erbe")
        case .documents: String(localized: "Wichtige Dokumente")
        }
    }

    /// What belongs here, shown above the entries.
    var hint: String {
        switch self {
        case .persons: String(localized: "Wer im Notfall Bescheid wissen soll: Partner, Familie, Bankberater, Steuerberatung, Arbeitgeber.")
        case .accounts: String(localized: "Aus GiroCrab übernommen. Ergänze, wer Vollmacht hat und was mit dem Konto geschehen soll.")
        case .assets: String(localized: "Depots und Sachwerte aus GiroCrab. Ergänze, wo Unterlagen liegen.")
        case .insurance: String(localized: "Aus „Abos & Verträge“ übernommen. Lebens- und Unfallversicherungen müssen oft schnell gemeldet werden.")
        case .contracts: String(localized: "Aus „Abos & Verträge“ übernommen. Lege fest, was gekündigt werden soll und was weiterläuft.")
        case .loans: String(localized: "Kredite und Darlehen aus GiroCrab. Ergänze, ob eine Restschuldversicherung besteht.")
        case .payments: String(localized: "Daueraufträge der Bank. Lege fest, welche weiterlaufen sollen.")
        case .home: String(localized: "Mietvertrag oder Grundbuch, Versorger, Hausverwaltung, Schlüssel.")
        case .digital: String(localized: "Nur wo Zugänge hinterlegt sind (z. B. Passwort-Manager, Notarin) – nie Passwörter selbst.")
        case .documents: String(localized: "Wo liegen Testament, Vorsorgevollmacht, Patientenverfügung, Bankvollmacht?")
        }
    }

    /// Entries a register without data from GiroCrab starts with (as suggestions to fill in).
    var suggestions: [String] {
        switch self {
        case .persons: [String(localized: "Vertrauensperson"), String(localized: "Bankberater"), String(localized: "Steuerberatung")]
        case .home: [String(localized: "Mietvertrag / Grundbuch"), String(localized: "Strom, Gas, Wasser")]
        case .digital: [String(localized: "E-Mail-Konto"), String(localized: "Cloud-Speicher"), String(localized: "Soziale Netzwerke")]
        case .documents: [String(localized: "Testament"), String(localized: "Vorsorgevollmacht"), String(localized: "Patientenverfügung"), String(localized: "Bankvollmacht")]
        default: []
        }
    }

    /// Whether entries get „Im Notfall: …“.
    var hasActions: Bool { [.insurance, .contracts, .payments, .accounts].contains(self) }
}

/// What should happen with an entry if something happens to the user.
enum EmergencyAction: String, Codable, CaseIterable, Identifiable {
    case reportNow, keep, cancel, check
    var id: String { rawValue }
    var title: String {
        switch self {
        case .reportNow: String(localized: "sofort melden")
        case .keep: String(localized: "weiterlaufen lassen")
        case .cancel: String(localized: "kündigen")
        case .check: String(localized: "prüfen")
        }
    }
}

struct EmergencyEntryInfo: Codable, Equatable {
    var note = ""
    var action: EmergencyAction?
    var checked = false
}

struct EmergencyCustomEntry: Codable, Equatable, Identifiable {
    var id = "c-" + UUID().uuidString
    var register: EmergencyRegister
    var title: String
}

/// Everything the user wrote into the folder; stored encrypted in the vault (setting `emergency.data`).
struct EmergencyData: Codable, Equatable {
    var notes: [String: String] = [:]
    var entries: [String: EmergencyEntryInfo] = [:]
    var custom: [EmergencyCustomEntry] = []
    /// Entry id → title of the GiroCrab entries when the folder was last saved, to show what changed.
    var lastVersion: [String: String] = [:]

    static let key = "emergency.data"

    static func decode(_ json: String?) -> EmergencyData {
        guard let data = json?.data(using: .utf8), let d = try? JSONDecoder().decode(EmergencyData.self, from: data) else { return EmergencyData() }
        return d
    }

    var json: String { (try? JSONEncoder().encode(self)).flatMap { String(data: $0, encoding: .utf8) } ?? "" }

    func info(_ id: String) -> EmergencyEntryInfo { entries[id] ?? EmergencyEntryInfo() }
}

/// One line of a register: from GiroCrab's data (accounts, contracts …) or written by the user.
struct EmergencyEntry: Identifiable, Equatable {
    let id: String
    let register: EmergencyRegister
    let title: String
    let detail: String
    let amount: String
    let custom: Bool
}

enum EmergencyRegisterState { case empty, partial, done }

extension EmergencyFolder {
    static func isInsurance(_ name: String) -> Bool {
        let n = name.lowercased()
        return ["versicher", "haftpflicht", "police", "hausrat", "rechtsschutz", "unfall", "kfz"].contains { n.contains($0) }
    }

    /// The entries GiroCrab knows, per register.
    static func autoEntries(accounts: [Account], subscriptions: [SubscriptionItem], orders: [StandingOrderInfo]) -> [EmergencyEntry] {
        let open = accounts.filter { $0.archivedUnix == nil }
        func account(_ a: Account, _ r: EmergencyRegister) -> EmergencyEntry {
            let ids = [a.iban.isEmpty ? a.accountNumber : BatchRow.grouped(a.iban), a.owner].filter { !$0.isEmpty }
            return EmergencyEntry(id: "acc-\(a.id)", register: r, title: a.bankName.isEmpty ? a.name : "\(a.name) · \(a.bankName)",
                                  detail: ids.joined(separator: " · "), amount: Money.format(a.balanceCents, currency: a.currency), custom: false)
        }
        var out: [EmergencyEntry] = []
        for a in open {
            switch WealthBucket.bucket(for: a) {
            case .cash: out.append(account(a, .accounts))
            case .securities, .tangibles: out.append(account(a, .assets))
            case .liabilities: out.append(account(a, a.kind == .loan ? .loans : .accounts))
            }
        }
        for s in subscriptions {
            var detail = [s.interval.label]
            if let end = s.details.contractEnd { detail.append(String(localized: "Laufzeit bis \(DateText.medium(end))")) }
            out.append(EmergencyEntry(id: "sub-\(s.id)", register: isInsurance(s.name) ? .insurance : .contracts, title: s.name,
                                      detail: detail.joined(separator: " · "), amount: Money.format(s.amountCents, currency: s.currency), custom: false))
        }
        for o in orders {
            out.append(EmergencyEntry(id: "so-\(o.id)", register: .payments, title: o.recipientName,
                                      detail: [rhythm(unit: o.timeUnit, interval: Int(o.interval)), o.accountName].filter { !$0.isEmpty }.joined(separator: " · "),
                                      amount: Money.format(-abs(o.amountCents)), custom: false))
        }
        return out
    }

    static func entries(_ register: EmergencyRegister, auto: [EmergencyEntry], data: EmergencyData) -> [EmergencyEntry] {
        auto.filter { $0.register == register }
            + data.custom.filter { $0.register == register }.map {
                EmergencyEntry(id: $0.id, register: register, title: $0.title, detail: "", amount: "", custom: true)
            }
    }

    /// Done: there are entries and every one is checked. Partial: something is filled in.
    static func state(_ register: EmergencyRegister, entries: [EmergencyEntry], data: EmergencyData) -> EmergencyRegisterState {
        let checked = entries.filter { data.info($0.id).checked }.count
        if !entries.isEmpty && checked == entries.count { return .done }
        let note = !(data.notes[register.rawValue] ?? "").isEmpty
        let written = entries.contains { !data.info($0.id).note.isEmpty }
        return checked > 0 || note || written ? .partial : .empty
    }

    /// What changed in GiroCrab's entries since the last saved version (titles); empty before the first save.
    static func changes(auto: [EmergencyEntry], last: [String: String]) -> (added: [String], removed: [String]) {
        guard !last.isEmpty else { return ([], []) }
        let now = Dictionary(auto.map { ($0.id, $0.title) }, uniquingKeysWith: { a, _ in a })
        let added = now.filter { last[$0.key] == nil }.map(\.value).sorted()
        let removed = last.filter { now[$0.key] == nil }.map(\.value).sorted()
        return (added, removed)
    }

    /// The printed sections: every register with its entries, the user's notes and the chosen action.
    static func printSections(auto: [EmergencyEntry], data: EmergencyData) -> [Section] {
        EmergencyRegister.allCases.compactMap { r in
            var rows = entries(r, auto: auto, data: data).map { e -> Row in
                let info = data.info(e.id)
                let detail = [e.detail, info.action.map { String(localized: "Im Notfall: \($0.title)") } ?? "", info.note]
                    .filter { !$0.isEmpty }.joined(separator: " · ")
                return Row(title: e.title, detail: detail, amount: e.amount)
            }
            if let note = data.notes[r.rawValue], !note.isEmpty { rows.append(Row(title: String(localized: "Hinweis"), detail: note)) }
            return rows.isEmpty ? nil : Section(title: "\(r.number) \(r.title)", rows: rows)
        }
    }

    /// „Was zuerst tun“: the first steps for the family, printed on a page of its own.
    static let firstSteps: [String] = [
        String(localized: "Sterbeurkunde beim Standesamt beantragen, gleich mehrere Ausfertigungen."),
        String(localized: "Banken informieren; Daueraufträge und Lastschriften prüfen (Register 2 und 7)."),
        String(localized: "Versicherungen melden – Lebens- und Unfallversicherungen oft innerhalb weniger Tage (Register 4)."),
        String(localized: "Arbeitgeber bzw. Rentenversicherung und Krankenkasse informieren."),
        String(localized: "Verträge und Abos kündigen oder übernehmen (Register 5)."),
        String(localized: "Vermieter, Hausverwaltung und Versorger informieren (Register 8)."),
        String(localized: "Ein Testament beim Nachlassgericht abliefern (Register 10)."),
    ]
}
