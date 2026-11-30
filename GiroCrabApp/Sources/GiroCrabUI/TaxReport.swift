import SwiftUI
import GiroCrabCore

/// "Steuer-Jahresübersicht" (docs/STEUER_UI.md): the bookings of a year sorted into the areas of the
/// tax return, by the categories the user assigns to each area. Bookings can be left out one by one;
/// both choices are remembered. Exported as PDF (sums) and CSV (every booking), to type into ELSTER.
/// GiroCrab only collects and adds up; what is deductible decides the tax office.
/// The forms („Anlagen“) of the income tax return, as the tax office names them; every area below
/// says in which form and section it belongs, so the totals can be checked against the original form.
enum TaxForm: String, CaseIterable, Identifiable {
    case n, specialExpenses, provision, av, household, extraordinary, child, kap, v
    var id: String { rawValue }

    var title: String {
        switch self {
        case .n: String(localized: "Anlage N")
        case .specialExpenses: String(localized: "Anlage Sonderausgaben")
        case .provision: String(localized: "Anlage Vorsorgeaufwand")
        case .av: String(localized: "Anlage AV")
        case .household: String(localized: "Anlage Haushaltsnahe Aufwendungen")
        case .extraordinary: String(localized: "Anlage Außergewöhnliche Belastungen")
        case .child: String(localized: "Anlage Kind")
        case .kap: String(localized: "Anlage KAP")
        case .v: String(localized: "Anlage V")
        }
    }

    var subtitle: String {
        switch self {
        case .n: String(localized: "Einkünfte aus nichtselbständiger Arbeit · Werbungskosten")
        case .specialExpenses: String(localized: "Kirchensteuer, Spenden, eigene Ausbildung")
        case .provision: String(localized: "Versicherungen und Altersvorsorge")
        case .av: String(localized: "Riester-Altersvorsorge")
        case .household: String(localized: "§ 35a EStG · nur Arbeits- und Fahrtkosten, unbar bezahlt")
        case .extraordinary: String(localized: "Krankheit, Pflege, Bestattung")
        case .child: String(localized: "Kinderbetreuung und Schulgeld")
        case .kap: String(localized: "Kapitalerträge · maßgeblich ist die Steuerbescheinigung der Bank")
        case .v: String(localized: "Vermietung und Verpachtung")
        }
    }
}

/// One area of the tax return that bookings can show (docs/STEUER_UI.md). Not every field of a form:
/// only what is paid or received through an account. The commute is entered as distance, not bookings.
enum TaxArea: String, CaseIterable, Identifiable, Codable {
    case workTools, training, homeOffice, unionFees, applications, businessTrips, doubleHousehold, moving
    case churchTax, donations, ownEducation
    case healthInsurance, basicPension, otherInsurance
    case riester
    case householdServices, craftsmen, householdHelp
    case medical, care, funeral
    case childcare, schoolFees
    case capital
    case rentIncome, rentCosts
    var id: String { rawValue }

    var form: TaxForm {
        switch self {
        case .workTools, .training, .homeOffice, .unionFees, .applications, .businessTrips, .doubleHousehold, .moving: .n
        case .churchTax, .donations, .ownEducation: .specialExpenses
        case .healthInsurance, .basicPension, .otherInsurance: .provision
        case .riester: .av
        case .householdServices, .craftsmen, .householdHelp: .household
        case .medical, .care, .funeral: .extraordinary
        case .childcare, .schoolFees: .child
        case .capital: .kap
        case .rentIncome, .rentCosts: .v
        }
    }

    var title: String {
        switch self {
        case .workTools: String(localized: "Arbeitsmittel")
        case .training: String(localized: "Fortbildungskosten")
        case .homeOffice: String(localized: "Arbeitszimmer / Homeoffice")
        case .unionFees: String(localized: "Berufsverbände und Gewerkschaft")
        case .applications: String(localized: "Bewerbungskosten")
        case .businessTrips: String(localized: "Reisekosten (beruflich)")
        case .doubleHousehold: String(localized: "Doppelte Haushaltsführung")
        case .moving: String(localized: "Umzugskosten (beruflich)")
        case .churchTax: String(localized: "Kirchensteuer")
        case .donations: String(localized: "Spenden und Mitgliedsbeiträge")
        case .ownEducation: String(localized: "Eigene Erstausbildung / Studium")
        case .healthInsurance: String(localized: "Kranken- und Pflegeversicherung")
        case .basicPension: String(localized: "Basis-Rente (Rürup)")
        case .otherInsurance: String(localized: "Haftpflicht, Unfall, Berufsunfähigkeit, Risikoleben")
        case .riester: String(localized: "Riester-Beiträge")
        case .householdServices: String(localized: "Haushaltsnahe Dienstleistungen")
        case .craftsmen: String(localized: "Handwerkerleistungen")
        case .householdHelp: String(localized: "Haushaltshilfe (Minijob)")
        case .medical: String(localized: "Krankheitskosten")
        case .care: String(localized: "Pflegekosten")
        case .funeral: String(localized: "Bestattungskosten")
        case .childcare: String(localized: "Kinderbetreuungskosten")
        case .schoolFees: String(localized: "Schulgeld")
        case .capital: String(localized: "Kapitalerträge")
        case .rentIncome: String(localized: "Mieteinnahmen")
        case .rentCosts: String(localized: "Werbungskosten Vermietung")
        }
    }

    var hint: String {
        switch self {
        case .workTools: String(localized: "Computer, Fachliteratur, Werkzeug, Berufskleidung")
        case .training: String(localized: "Kurse, Seminare, Prüfungen, Fachbücher")
        case .homeOffice: String(localized: "meist die Tagespauschale statt Buchungen")
        case .unionFees: String(localized: "Gewerkschafts- und Verbandsbeiträge")
        case .applications: String(localized: "Mappen, Porto, Fahrten zu Gesprächen")
        case .businessTrips: String(localized: "Fahrt, Übernachtung, soweit nicht erstattet")
        case .doubleHousehold: String(localized: "Zweitwohnung am Arbeitsort, Heimfahrten")
        case .moving: String(localized: "Umzug aus beruflichem Anlass")
        case .churchTax: String(localized: "gezahlte Kirchensteuer (nicht die vom Lohn)")
        case .donations: String(localized: "Zuwendungsbestätigung aufheben")
        case .ownEducation: String(localized: "erste Ausbildung oder Erststudium")
        case .healthInsurance: String(localized: "eigene Beiträge, soweit nicht vom Lohn abgezogen")
        case .basicPension: String(localized: "zertifizierte Basisrentenverträge")
        case .otherInsurance: String(localized: "sonstige Vorsorgeaufwendungen")
        case .riester: String(localized: "eigene Beiträge zum Riester-Vertrag")
        case .householdServices: String(localized: "Reinigung, Garten, Winterdienst, Treppenhaus")
        case .craftsmen: String(localized: "Renovierung, Reparatur, Wartung – Arbeitskosten")
        case .householdHelp: String(localized: "angemeldet bei der Minijob-Zentrale")
        case .medical: String(localized: "Zuzahlungen, Brille, Zahnersatz, Medikamente")
        case .care: String(localized: "Pflegeheim, Pflegedienst")
        case .funeral: String(localized: "soweit nicht aus dem Nachlass bezahlt")
        case .childcare: String(localized: "Kita, Tagesmutter, Hort (bis 14 Jahre)")
        case .schoolFees: String(localized: "Privatschule, ohne Verpflegung")
        case .capital: String(localized: "Zinsen, Dividenden, Ausschüttungen")
        case .rentIncome: String(localized: "Kaltmiete und Umlagen der Mieter")
        case .rentCosts: String(localized: "Darlehenszinsen, Instandhaltung, Grundsteuer, Versicherung")
        }
    }

    /// What counts here, in plain words (tax year 2025, without guarantee).
    var explanation: String {
        switch self {
        case .workTools: String(localized: "Gegenstände, die du (fast) nur für den Beruf nutzt: Computer, Fachbücher, Werkzeug, typische Berufskleidung. Bis 800 € netto pro Gegenstand sofort absetzbar, teurere über mehrere Jahre. Wird privat mitgenutzt, zählt nur der berufliche Anteil. Alle Werbungskosten zusammen wirken erst, wenn sie den Arbeitnehmer-Pauschbetrag (1.230 €) übersteigen.")
        case .training: String(localized: "Kosten für Weiterbildung im ausgeübten oder angestrebten Beruf: Kursgebühren, Prüfungen, Fachliteratur, Fahrten zum Kurs. Was der Arbeitgeber erstattet, zählt nicht.")
        case .homeOffice: String(localized: "Für jeden Tag überwiegend zu Hause gibt es die Tagespauschale von 6 € (höchstens 1.260 € im Jahr) – dafür braucht es keine Buchungen, nur die Zahl der Tage. Nur ein abgeschlossenes Arbeitszimmer als Mittelpunkt der Arbeit erlaubt die tatsächlichen Kosten.")
        case .unionFees: String(localized: "Beiträge an Gewerkschaften und Berufsverbände in voller Höhe.")
        case .applications: String(localized: "Kosten für Bewerbungen: Mappen, Fotos, Porto, Fahrten zu Vorstellungsgesprächen (soweit nicht erstattet) – auch wenn es nicht geklappt hat.")
        case .businessTrips: String(localized: "Beruflich veranlasste Reisen außerhalb der ersten Tätigkeitsstätte: Fahrt, Übernachtung, Verpflegungspauschalen – abzüglich dessen, was der Arbeitgeber steuerfrei erstattet hat.")
        case .doubleHousehold: String(localized: "Wer am Arbeitsort eine Zweitwohnung braucht und den Lebensmittelpunkt woanders hat: Miete der Zweitwohnung (bis 1.000 € im Monat), eine Heimfahrt pro Woche, Umzug.")
        case .moving: String(localized: "Umzüge aus beruflichem Anlass (neue Stelle, deutlich kürzerer Arbeitsweg): Transport, Makler für die Mietwohnung, doppelte Miete, Umzugspauschale.")
        case .churchTax: String(localized: "Kirchensteuer, die du selbst gezahlt hast (z. B. auf Kapitalerträge oder als Nachzahlung), abzüglich Erstattungen. Die Kirchensteuer vom Lohn steht schon in der Lohnsteuerbescheinigung.")
        case .donations: String(localized: "Spenden und Mitgliedsbeiträge an gemeinnützige Organisationen und Parteien. Bis 300 € je Spende genügt der Kontoauszug, darüber die Zuwendungsbestätigung. Bis 20 % der Einkünfte absetzbar.")
        case .ownEducation: String(localized: "Kosten der eigenen ersten Ausbildung oder des Erststudiums ohne Dienstverhältnis: bis 6.000 € im Jahr als Sonderausgaben. Eine Zweitausbildung gehört dagegen zu den Werbungskosten.")
        case .healthInsurance: String(localized: "Beiträge zur Basis-Kranken- und Pflegeversicherung voll, Zusatzleistungen begrenzt. Bei Angestellten stehen sie meist schon in der Lohnsteuerbescheinigung – hier nur, was du selbst überwiesen hast (z. B. freiwillig oder privat versichert).")
        case .basicPension: String(localized: "Beiträge zu einem zertifizierten Basisrentenvertrag (Rürup). Seit 2023 voll absetzbar bis zum Höchstbetrag; der Anbieter meldet die Beiträge meist selbst ans Finanzamt.")
        case .otherInsurance: String(localized: "Haftpflicht-, Unfall-, Berufsunfähigkeits- und Risikolebensversicherung. Sie teilen sich einen gemeinsamen Höchstbetrag mit der Kranken- und Pflegeversicherung, der oft schon ausgeschöpft ist – eintragen schadet trotzdem nicht.")
        case .riester: String(localized: "Eigene Beiträge zum Riester-Vertrag. Der Anbieter übermittelt sie; in der Anlage AV gibst du vor allem die Vertragsdaten an. Das Finanzamt prüft, ob Zulage oder Sonderausgabenabzug günstiger ist.")
        case .householdServices: String(localized: "Dienstleistungen im Haushalt: Reinigung, Gartenpflege, Winterdienst, Treppenhausreinigung (auch aus der Nebenkostenabrechnung). 20 % der Arbeitskosten werden direkt von der Steuer abgezogen, höchstens 4.000 € im Jahr. Nur mit Rechnung und Überweisung, nicht bar.")
        case .craftsmen: String(localized: "Renovierung, Reparatur, Wartung und Modernisierung im eigenen Haushalt. 20 % der Arbeits- und Fahrtkosten (ohne Material) werden von der Steuer abgezogen, höchstens 1.200 € im Jahr. Rechnung und Überweisung nötig.")
        case .householdHelp: String(localized: "Eine Haushaltshilfe im Minijob, angemeldet über das Haushaltsscheckverfahren: 20 % der Kosten, höchstens 510 € im Jahr direkt von der Steuer.")
        case .medical: String(localized: "Selbst getragene Krankheitskosten: Zuzahlungen, Medikamente auf Rezept, Brille, Zahnersatz, Fahrten zur Behandlung. Sie wirken erst über der „zumutbaren Belastung“, die vom Einkommen und der Familie abhängt.")
        case .care: String(localized: "Kosten für Pflegeheim, Pflegedienst oder Betreuung, soweit sie nicht von der Pflegekasse getragen werden. Alternativ gibt es Pflege-Pauschbeträge für pflegende Angehörige.")
        case .funeral: String(localized: "Bestattungskosten für nahe Angehörige, soweit sie nicht aus dem Nachlass oder einer Versicherung bezahlt werden.")
        case .childcare: String(localized: "Kita, Kindergarten, Tagesmutter, Hort, Babysitter für Kinder bis 14 Jahre. Ab 2025 zählen 80 % der Kosten, höchstens 4.800 € je Kind. Verpflegung zählt nicht, bezahlt werden muss per Überweisung.")
        case .schoolFees: String(localized: "Schulgeld für eine anerkannte Privatschule: 30 %, höchstens 5.000 € je Kind. Kosten für Unterkunft, Verpflegung und Betreuung gehören nicht dazu.")
        case .capital: String(localized: "Zinsen, Dividenden und Ausschüttungen. Meist ist die Abgeltungsteuer schon abgezogen; maßgeblich sind die Steuerbescheinigungen der Banken. Die Anlage KAP lohnt sich vor allem, wenn der Sparer-Pauschbetrag (1.000 €, zusammen 2.000 €) nicht ausgeschöpft wurde.")
        case .rentIncome: String(localized: "Mieteinnahmen samt Umlagen, die Mieter gezahlt haben, für jede vermietete Wohnung getrennt.")
        case .rentCosts: String(localized: "Kosten der Vermietung: Darlehenszinsen (nicht die Tilgung), Instandhaltung, Grundsteuer, Versicherungen, Verwaltung, Abschreibung des Gebäudes.")
        }
    }

    /// Money that comes in (income areas); all others count what went out.
    var isIncome: Bool { self == .capital || self == .rentIncome }

    /// Words in a category name that suggest the area, for the first start (the user changes it).
    var keywords: [String] {
        switch self {
        case .workTools: ["arbeitsmittel", "fachliteratur", "berufskleidung", "werkzeug"]
        case .training: ["fortbildung", "weiterbildung", "seminar", "kurs"]
        case .homeOffice: ["arbeitszimmer", "homeoffice"]
        case .unionFees: ["gewerkschaft", "berufsverband"]
        case .applications: ["bewerbung"]
        case .businessTrips: ["dienstreise", "reisekosten"]
        case .doubleHousehold: ["zweitwohnung", "doppelte haushalt"]
        case .moving: ["umzug"]
        case .churchTax: ["kirchensteuer"]
        case .donations: ["spende", "mitgliedsbeitr"]
        case .ownEducation: ["studium", "ausbildung", "studiengebühr"]
        case .healthInsurance: ["krankenversicherung", "krankenkasse", "pflegeversicherung"]
        case .basicPension: ["rürup", "basisrente"]
        case .otherInsurance: ["haftpflicht", "unfallversicherung", "berufsunfähig", "risikoleben"]
        case .riester: ["riester"]
        case .householdServices: ["reinigung", "garten", "winterdienst", "haushaltsnah"]
        case .craftsmen: ["handwerk", "reparatur", "renovierung", "wartung"]
        case .householdHelp: ["haushaltshilfe", "putzhilfe", "minijob"]
        case .medical: ["arzt", "apotheke", "zahnarzt", "brille", "krankheit", "gesundheit"]
        case .care: ["pflege"]
        case .funeral: ["bestattung", "beerdigung"]
        case .childcare: ["kita", "kindergarten", "kinderbetreuung", "tagesmutter", "hort"]
        case .schoolFees: ["schulgeld", "privatschule"]
        case .capital: ["zins", "dividend", "ausschüttung", "kapitalertr"]
        case .rentIncome: ["mieteinnahme"]
        case .rentCosts: ["vermietung", "grundsteuer"]
        }
    }
}

enum TaxReport {
    static let areasKey = "tax.areas"
    static let excludedKey = "tax.excluded"
    /// Bookings put into an area one by one (right click in the booking list); they win over the
    /// category assignment.
    static let singleKey = "tax.bookingAreas"
    /// Bookings the user confirmed with „Ja“ (step 2, „Vorschläge prüfen“).
    static let reviewedKey = "tax.reviewed"
    /// Forms switched off in „Was trifft auf dich zu?“.
    static let hiddenFormsKey = "tax.hiddenForms"

    static func singles(_ json: String) -> [Int64: TaxArea] {
        guard let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([String: TaxArea].self, from: data) else { return [:] }
        return Dictionary(uniqueKeysWithValues: decoded.compactMap { k, v in Int64(k).map { ($0, v) } })
    }

    static func encodeSingles(_ map: [Int64: TaxArea]) -> String {
        let plain = Dictionary(uniqueKeysWithValues: map.map { (String($0.key), $0.value) })
        return (try? JSONEncoder().encode(plain)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }

    /// The rows of every area: by category, then the single assignments, which move a booking out
    /// of the area its category would give it.
    static func merge(byCategory: [TaxArea: [Booking]], singles: [Int64: TaxArea], singled: [Booking]) -> [TaxArea: [Booking]] {
        var out: [TaxArea: [Booking]] = [:]
        // a booking counts once: in the first area (form order) whose categories hold it
        var used = Set<Int64>()
        for area in TaxArea.allCases {
            guard let rows = byCategory[area] else { continue }
            out[area] = rows.filter { (singles[$0.id] == nil || singles[$0.id] == area) && used.insert($0.id).inserted }
        }
        for b in singled {
            guard let area = singles[b.id] else { continue }
            if !(out[area] ?? []).contains(where: { $0.id == b.id }) { out[area, default: []].append(b) }
        }
        return out.mapValues { $0.sorted { $0.bookingDate < $1.bookingDate } }
    }

    /// Categories per area: the saved choice, else a suggestion from the category names.
    static func areas(saved: String, categories: [GiroCrabCore.Category]) -> [TaxArea: [Int64]] {
        if let data = saved.data(using: .utf8), let decoded = try? JSONDecoder().decode([TaxArea: [Int64]].self, from: data) {
            return decoded
        }
        var out: [TaxArea: [Int64]] = [:]
        for area in TaxArea.allCases {
            out[area] = categories.filter { c in area.keywords.contains { c.name.lowercased().contains($0) } }.map(\.id)
        }
        return out
    }

    static func encode(_ areas: [TaxArea: [Int64]]) -> String {
        (try? JSONEncoder().encode(areas)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }

    /// The amount a booking adds to an area: what went out (or, for capital income, what came in).
    static func amount(_ b: Booking, area: TaxArea) -> Int64 { area.isIncome ? b.amountCents : -b.amountCents }

    /// CSV for a spreadsheet or the tax software: one line per booking that counts.
    static func csv(_ rows: [(TaxArea, Booking)]) -> String {
        func field(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        var lines = ["Anlage;Bereich;Datum;Empfänger;Verwendungszweck;Betrag"]
        for (area, b) in rows {
            let euros = String(format: "%.2f", Double(amount(b, area: area)) / 100).replacingOccurrences(of: ".", with: ",")
            lines.append([field(area.form.title), field(area.title), b.bookingDate, field(b.merchant.name.isEmpty ? b.counterparty : b.merchant.name),
                          field(b.purpose), euros].joined(separator: ";"))
        }
        return lines.joined(separator: "\n") + "\n"
    }
}

struct TaxReportSheet: View {
    /// Shown as a page of the window (top tab) instead of a dialog: no cancel / close button.
    var embedded = false

    init(embedded: Bool = false) { self.embedded = embedded }

    @Environment(AppModel.self) var model
    @Environment(\.dismiss) private var dismiss
    @AppStorage(TaxReport.areasKey) var savedAreas = ""
    @AppStorage(TaxReport.excludedKey) var savedExcluded = ""
    @AppStorage(TaxReport.singleKey) var savedSingles = ""
    @State var year = Calendar.current.component(.year, from: Date()) - 1
    @State var area: TaxArea = .workTools
    @State var bookings: [TaxArea: [Booking]] = [:]
    @AppStorage(TaxReport.reviewedKey) var savedReviewed = ""
    @AppStorage(TaxReport.hiddenFormsKey) var savedHidden = ""
    @State var mode: TaxMode = .summary
    @State var showsEmpty = false
    @State var triedRunningYear = false
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    var compact: Bool { sizeClass == .compact }
    #else
    var compact: Bool { false }
    #endif
    @State var profileOpen = false

    var areas: [TaxArea: [Int64]] { TaxReport.areas(saved: savedAreas, categories: model.categories) }
    func single(_ a: TaxArea) -> [Int64] { TaxReport.singles(savedSingles).filter { $0.value == a }.map(\.key) }

    var excluded: Set<Int64> { Set(savedExcluded.split(separator: ",").compactMap { Int64($0) }) }

    func counted(_ a: TaxArea) -> [Booking] { (bookings[a] ?? []).filter { !excluded.contains($0.id) } }
    func sum(_ a: TaxArea) -> Int64 { counted(a).reduce(0) { $0 + TaxReport.amount($1, area: a) } }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Dein Steuerjahr \(String(year))").appFont(.title3, weight: .bold)
                    Text("GiroCrab sammelt und rechnet zusammen. Ob etwas absetzbar ist, entscheidet das Finanzamt.")
                        .appFont(.caption).foregroundStyle(Theme.warning)
                }
                Spacer()
                Picker("Jahr", selection: $year) {
                    let now = Calendar.current.component(.year, from: Date())
                    ForEach((now - 4...now).reversed(), id: \.self) { Text(verbatim: "\($0)").tag($0) }
                }
                .frame(width: 140)
            }
            .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 10)
            stepBar.padding(.horizontal, 16).padding(.bottom, 12)
            Divider()
            switch mode {
            case .summary: summary
            case .transfer: transfer
            case .form(let form): formView(form)
            case .review: review
            }
            Divider()
            footer
        }
        // as a dialog it needs room; as a page it takes the column it gets (iPad, iPhone)
        .frame(minWidth: embedded ? 0 : 900, minHeight: embedded ? 0 : 620)
        .task(id: "\(year)#\(savedAreas)#\(savedSingles)#\(model.categories.count)") { await load() }
    }

    @ViewBuilder private var review: some View {
        if compact {
            // iPhone: the areas as a menu above the bookings
            VStack(alignment: .leading, spacing: 0) {
                Menu {
                    ForEach(TaxForm.allCases.filter { !hiddenForms.contains($0) }) { form in
                        Section(form.title) {
                            ForEach(TaxArea.allCases.filter { $0.form == form }) { a in Button(a.title) { area = a } }
                        }
                    }
                } label: {
                    HStack { Text(area.title).appFont(.headline); Image(systemName: "chevron.down").appFont(.caption) }
                }
                .padding(.horizontal, 16).padding(.top, 10)
                detail
            }
        } else {
            HStack(spacing: 0) {
                // grouped like the tax office's forms, so every total can be found in the original
                List(selection: Binding(get: { area }, set: { if let v = $0 { area = v } })) {
                    ForEach(TaxForm.allCases.filter { !hiddenForms.contains($0) }) { form in
                        Section {
                            ForEach(TaxArea.allCases.filter { $0.form == form }) { a in
                                HStack {
                                    Text(a.title).appFont(.callout).lineLimit(1)
                                    Spacer()
                                    if needsReview(a) > 0 {
                                        Circle().fill(Theme.warning).frame(width: 6, height: 6).help("Zu prüfen")
                                    }
                                    if sum(a) != 0 {
                                        Text(Money.format(sum(a))).appFont(.caption, weight: .semibold, monospacedDigit: true).sensitive(.amounts)
                                    }
                                }
                                .tag(a)
                            }
                        } header: {
                            Text(form.title).appFont(.caption, weight: .semibold)
                        }
                    }
                }
                .frame(width: 300)
                Divider()
                detail
            }
        }
    }

    private var footer: some View {
            HStack {
                if !embedded { Button("Schließen") { dismiss() } }
                Spacer()
                Button("Als CSV sichern …") { saveCSV() }
                Button("Als PDF sichern …") { savePDF() }.buttonStyle(.borderedProminent)
            }
            .padding(16)
    }

    var detail: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button("‹ Zur Zusammenfassung") { mode = .summary }.macLinkButton().appFont(.caption)
            // where the total goes in the original form (field names; the line numbers change every year)
            VStack(alignment: .leading, spacing: 2) {
                Text("Im Formular: \(area.form.title) › \(area.title)").appFont(.caption, weight: .semibold).foregroundStyle(Theme.accent)
                Text(area.form.subtitle).appFont(.caption2).foregroundStyle(Theme.secondary)
            }
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(area.title).appFont(.headline)
                    Text(area.hint).appFont(.caption).foregroundStyle(Theme.secondary)
                }
                Spacer()
                Menu(categoryLabel) {
                    ForEach(model.categories.filter { $0.depth == 0 }) { top in
                        categoryToggle(top)
                        ForEach(model.categories.filter { $0.parentId == top.id }) { categoryToggle($0, indent: true) }
                    }
                }
                .fixedSize()
                .help("Welche Kategorien in diesen Bereich zählen")
            }
            // what belongs here, so the totals can be checked before they go into the form
            Text(area.explanation)
                .appFont(.callout).foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.systemSurface))
            if (areas[area] ?? []).isEmpty && single(area).isEmpty {
                Text("Noch keine Kategorie zugeordnet. Wähle oben rechts, welche Kategorien hierher gehören.")
                    .appFont(.callout).foregroundStyle(Theme.secondary)
            } else if (bookings[area] ?? []).isEmpty {
                Text("Nichts gefunden. Passende Buchungen holst du so hierher: oben rechts eine Kategorie wählen, oder in der Buchungsliste per Rechtsklick › „Für die Steuererklärung“.")
                    .appFont(.callout).foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            List((bookings[area] ?? []) as [Booking], id: \.id) { b in
                HStack(spacing: 10) {
                    ReviewChoice(state: reviewState(b.id), yes: { confirm(b.id) }, no: { setExcluded(b.id, true) })
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 4) {
                            Text(b.merchant.name.isEmpty ? b.counterparty : b.merchant.name).appFont(.callout, weight: .medium).sensitive()
                            if TaxReport.singles(savedSingles)[b.id] != nil {
                                Image(systemName: "hand.point.up.left").appFont(.caption2).foregroundStyle(Theme.accent)
                                    .help("Einzeln zugeordnet")
                            }
                        }
                        Text("\(DateText.medium(b.bookingDate)) · \(b.categoryName) · \(b.purpose)")
                            .appFont(.caption).foregroundStyle(Theme.secondary).lineLimit(1).sensitive()
                    }
                    Spacer()
                    Text(Money.format(TaxReport.amount(b, area: area))).appFont(.callout, monospacedDigit: true)
                        .foregroundStyle(excluded.contains(b.id) ? AnyShapeStyle(Theme.tertiary) : AnyShapeStyle(.primary))
                        .sensitive(.amounts)
                }
            }
            HStack {
                Text("\(counted(area).count) von \((bookings[area] ?? []).count) Buchungen zählen").appFont(.caption).foregroundStyle(Theme.secondary)
                if needsReview(area) > 0 {
                    Button("Alle übrigen bestätigen") { confirmAll(area) }.macLinkButton().appFont(.caption)
                }
                Spacer()
                Button("Formular ansehen") { mode = .form(area.form) }.macLinkButton().appFont(.caption)
                Text("Summe \(Money.format(sum(area)))").appFont(.callout, weight: .semibold, monospacedDigit: true).sensitive(.amounts)
            }
        }
        .padding(16)
    }

    private func categoryToggle(_ c: GiroCrabCore.Category, indent: Bool = false) -> some View {
        Toggle(isOn: Binding(get: { areas[area]?.contains(c.id) ?? false }, set: { on in
            var all = areas
            var list = all[area] ?? []
            if on { list.append(c.id) } else { list.removeAll { $0 == c.id } }
            all[area] = list
            savedAreas = TaxReport.encode(all)
        })) { Text(verbatim: (indent ? "   " : "") + c.name) }
    }

    func setExcluded(_ id: Int64, _ out: Bool) {
        var set = excluded
        if out { set.insert(id) } else { set.remove(id) }
        savedExcluded = set.sorted().map(String.init).joined(separator: ",")
    }

    private func load() async {
        let map = areas
        var template = model.currentFilter
        template.accountIds = []
        template.includeSubcategories = true
        template.uncategorizedOnly = false
        template.search = nil
        template.dateFrom = "\(year)-01-01"
        template.dateTo = "\(year)-12-31"
        template.limit = 5000
        template.offset = 0
        template.scope = .all
        template.merchantKey = nil
        template.direction = .all
        template.checked = nil
        template.tagIds = []
        template.untaggedOnly = false
        template.amountMinCents = nil
        template.amountMaxCents = nil
        template.categoryRanges = []
        let filter = template
        let singles = TaxReport.singles(savedSingles)
        let result = try? await model.vaultOffMain { vault -> [TaxArea: [Booking]] in
            var out: [TaxArea: [Booking]] = [:]
            for (area, ids) in map {
                var seen = Set<Int64>()
                var rows: [Booking] = []
                for id in ids {
                    var f = filter
                    f.categoryId = id
                    for b in try vault.listTransactions(filter: f).transactions where seen.insert(b.id).inserted
                        && TaxReport.amount(b, area: area) > 0 {
                        rows.append(b)
                    }
                }
                out[area] = rows
            }
            // single assignments: the year's bookings once, picked by id
            var singled: [Booking] = []
            if !singles.isEmpty {
                var f = filter
                f.categoryId = nil
                f.limit = 100_000
                singled = try vault.listTransactions(filter: f).transactions.filter { singles[$0.id] != nil }
            }
            return TaxReport.merge(byCategory: out, singles: singles, singled: singled)
        }
        if let result = result ?? nil {
            bookings = result
            // the previous year is empty (new user, short history): show the running year instead, once
            let now = Calendar.current.component(.year, from: Date())
            if !triedRunningYear, year == now - 1, result.values.allSatisfy(\.isEmpty) {
                triedRunningYear = true
                year = now
            }
        }
    }

    private func rows() -> [(TaxArea, Booking)] { TaxArea.allCases.flatMap { a in counted(a).map { (a, $0) } } }

    func saveCSV() {
        model.presentExportFile(data: Data(TaxReport.csv(rows()).utf8), format: .csv,
                                filename: String(localized: "Steuer \(String(year))") + ".csv")
    }

    func savePDF() {
        let page = TaxReportPage(year: year, sums: TaxArea.allCases.map { ($0, sum($0), counted($0).count) })
            .environment(\.colorScheme, .light)
        guard let data = PDFPage.data(of: page, size: FinanceReportPage.size) else { return }
        model.presentExportFile(data: data, format: .pdf, filename: String(localized: "Steuer \(String(year))") + ".pdf")
    }
}

private struct TaxReportPage: View {
    let year: Int
    let sums: [(TaxArea, Int64, Int)]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Steuer-Jahresübersicht \(String(year))").font(.system(size: 20, weight: .bold))
            Text("Erstellt mit GiroCrab am \(Date().formatted(date: .long, time: .omitted)) aus den eigenen Kontodaten.")
                .font(.system(size: 10)).foregroundStyle(.secondary)
            VStack(spacing: 0) {
                ForEach(sums.filter { $0.2 > 0 }, id: \.0) { area, cents, count in
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(area.title).font(.system(size: 11, weight: .semibold))
                            Text("\(area.form.title) · \(area.hint)").font(.system(size: 8)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(count) Buchungen").font(.system(size: 9)).foregroundStyle(.secondary)
                        Text(Money.format(cents)).font(.system(size: 11, weight: .semibold)).monospacedDigit().frame(width: 100, alignment: .trailing)
                    }
                    .padding(.vertical, 7)
                    .overlay(alignment: .bottom) { Rectangle().fill(Color.gray.opacity(0.25)).frame(height: 0.5) }
                }
            }
            Text("Nur Bereiche mit Buchungen. Die einzelnen Buchungen stehen in der CSV-Datei; die Summen gehören in die genannte Anlage und den gleichnamigen Abschnitt.")
                .font(.system(size: 9)).foregroundStyle(.secondary)
            Spacer()
            Divider()
            Text("Keine Steuerberatung: GiroCrab ordnet nur zu und rechnet zusammen. Ob und in welcher Höhe etwas absetzbar ist, entscheidet das Finanzamt.")
                .font(.system(size: 8)).foregroundStyle(.secondary)
        }
        .padding(40)
        .frame(width: FinanceReportPage.size.width, height: FinanceReportPage.size.height, alignment: .topLeading)
        .background(Color.white)
        .foregroundStyle(Color.black)
    }
}

/// "Für die Steuererklärung" in a booking's context menu: puts this one booking into an area of the
/// tax overview, whatever its category (docs/STEUER_UI.md).
struct TaxAreaMenu: View {
    let booking: Booking
    @AppStorage(TaxReport.singleKey) private var saved = ""

    var body: some View {
        let current = TaxReport.singles(saved)[booking.id]
        Menu("Für die Steuererklärung", systemImage: "doc.text") {
            ForEach(TaxForm.allCases) { form in
                Menu(form.title) {
                    ForEach(TaxArea.allCases.filter { $0.form == form }) { area in
                        Toggle(area.title, isOn: Binding(get: { current == area }, set: { on in set(on ? area : nil) }))
                    }
                }
            }
            if current != nil {
                Divider()
                Button("Zuordnung entfernen") { set(nil) }
            }
        }
    }

    private func set(_ area: TaxArea?) {
        var map = TaxReport.singles(saved)
        map[booking.id] = area
        saved = TaxReport.encodeSingles(map)
    }
}
