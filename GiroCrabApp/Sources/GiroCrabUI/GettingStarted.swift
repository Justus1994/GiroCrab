import SwiftUI
#if os(macOS)
import AppKit
#endif

/// „Erste Schritte“: a short guide in the built-in help, also as a PDF to print (docs/ANLEITUNG_UI.md).
/// Only what is needed to start; every step says what can be left out.
enum GettingStartedGuide {
    struct Step: Identifiable {
        let id: Int
        let de: (title: String, body: String)
        let en: (title: String, body: String)
        func title(_ lang: String) -> String { lang == "en" ? en.title : de.title }
        func body(_ lang: String) -> String { lang == "en" ? en.body : de.body }
    }

    static let steps: [Step] = [
        Step(id: 1,
             de: ("Tresor anlegen", "Beim ersten Start legt GiroCrab einen verschlüsselten Tresor auf deinem Mac an. Merke dir das Passwort gut: ohne es kommt niemand an die Daten, auch nicht GiroCrab."),
             en: ("Create the vault", "On first launch GiroCrab creates an encrypted vault on your Mac. Keep the password safe: without it nobody can open the data, not even GiroCrab.")),
        Step(id: 2,
             de: ("Bank verbinden", "*Ablage › Bank hinzufügen …*, Bank suchen, mit den Online-Banking-Zugangsdaten anmelden und die TAN bestätigen. Wer schon Daten hat, kann sie stattdessen über *Ablage › Vorhandene Daten importieren …* übernehmen."),
             en: ("Connect a bank", "*File › Add bank …*, search your bank, sign in with your online-banking credentials and confirm the TAN. If you already have data, import it via *File › Import existing data …* instead.")),
        Step(id: 3,
             de: ("Übersicht lesen", "Die Startseite „Übersicht“ zeigt, was verfügbar ist, was diese Woche fällig wird und wo etwas zu tun ist. Unter „Ansicht anpassen …“ blendest du Kacheln ein und aus; am Griff ⠿ verschiebst du sie."),
             en: ("Read the overview", "The start page „Übersicht“ shows what is available, what is due this week and where something needs doing. „Ansicht anpassen …“ shows or hides tiles; drag a tile at its grip ⠿ to move it.")),
        Step(id: 4,
             de: ("Neue Umsätze einordnen", "Neue Buchungen stehen unter „Neue Umsätze“. GiroCrab schlägt Kategorien vor; ein Klick übernimmt sie. Ordnest du einen Händler zweimal gleich ein, bietet GiroCrab an, das künftig immer so zu machen. Mehr ist nicht nötig – Regeln von Hand braucht kaum jemand."),
             en: ("Sort new bookings", "New bookings are listed under „Neue Umsätze“. GiroCrab suggests categories; one click accepts them. Sort a merchant the same way twice and GiroCrab offers to do it always. That is all it takes – hardly anyone needs hand-made rules.")),
        Step(id: 5,
             de: ("Zahlungen im Blick", "Unter „Zahlungen“ in der Seitenleiste: „Geplant“ (was die Bank noch ausführt), „Lastschriften“ und „Abos & Verträge“. Trägst du bei einem Vertrag Laufzeit und Kündigungsfrist ein, erinnert die Übersicht rechtzeitig."),
             en: ("Keep an eye on payments", "Under „Zahlungen“ in the sidebar: „Geplant“ (what the bank will still carry out), „Lastschriften“ and „Abos & Verträge“. Enter a contract's term and notice period and the overview reminds you in time.")),
        Step(id: 6,
             de: ("Auswerten", "Der Reiter „Auswertung“ zeigt Ausgaben, Einnahmen und die Haushaltsrechnung (GuV). „Monat als PDF …“ druckt einen Monat; ein Klick auf eine Kategorie zeigt ihre Buchungen."),
             en: ("Analyse", "The „Auswertung“ tab shows expenses, income and the household statement. „Monat als PDF …“ prints a month; click a category to see its bookings.")),
        Step(id: 7,
             de: ("Für die Bank", "Brauchst du für einen Kredit eine Übersicht deiner Finanzen, wähle in der Auswertung „Für die Bank“, hake die Konten an, die hineingehören, und sichere die Seiten als PDF. Nur was du ankreuzt, steht darin."),
             en: ("For the bank", "Need an overview of your finances for a loan? Choose „Für die Bank“ in the analysis, tick the accounts that belong in it and save the pages as a PDF. Only what you tick is included.")),
        Step(id: 8,
             de: ("Steuer", "Der Reiter „Steuer“ sammelt, was für die Steuererklärung zählt, nach Anlagen sortiert und mit einer Erklärung je Bereich. Einzelne Buchungen ordnest du per Rechtsklick › „Für die Steuererklärung“ zu. Alles andere bleibt draußen."),
             en: ("Tax", "The „Steuer“ tab collects what matters for the tax return, sorted by form and explained per area. Assign single bookings with right-click › „Für die Steuererklärung“. Everything else stays out.")),
        Step(id: 9,
             de: ("Vorsorgen", "Die Notfallmappe (Kachel auf der Übersicht) listet Konten, Depots, Kredite, Verträge und Daueraufträge für deine Angehörigen. Einmal im Jahr aktualisieren und ausgedruckt sicher aufbewahren."),
             en: ("Be prepared", "The emergency folder (tile on the overview) lists accounts, depots, loans, contracts and standing orders for your family. Update it once a year and keep the printout safe.")),
        Step(id: 10,
             de: ("Nach Geschmack", "*Einstellungen › Darstellung*: Grundton und Akzentfarbe. *Einstellungen › Allgemein*: Dichte und Kopfbereich (voll, kompakt, aus). Mehr Schalter braucht es für den Anfang nicht."),
             en: ("To taste", "*Settings › Appearance*: base tone and accent colour. *Settings › General*: density and header (full, compact, off). No other switches are needed to start.")),
    ]

    /// The guide as the first help topic, so the help search finds it too.
    static var topic: HelpTopic {
        func text(_ lang: String) -> String {
            steps.map { "**\($0.id). \($0.title(lang))** – \($0.body(lang))" }.joined(separator: "\n\n")
        }
        return HelpTopic(id: "guide", icon: "list.number",
                         title: ["de": "Erste Schritte – die Anleitung", "en": "First steps – the guide"],
                         body: ["de": text("de"), "en": text("en")],
                         keywords: ["anleitung", "guide", "einstieg", "start", "pdf"])
    }

    #if os(macOS)
    /// Saves the guide as a PDF where the user chooses.
    @MainActor
    static func savePDF(language: String) {
        let pages = stride(from: 0, to: steps.count, by: 5).map { i in
            AnyView(GuidePage(steps: Array(steps[i..<min(i + 5, steps.count)]), language: language, first: i == 0)
                .environment(\.colorScheme, .light))
        }
        guard let data = PDFPage.data(pages: pages, size: FinanceReportPage.size) else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = (language == "en" ? "GiroCrab First steps" : "GiroCrab Erste Schritte") + ".pdf"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? data.write(to: url)
    }
    #endif
}

private struct GuidePage: View {
    let steps: [GettingStartedGuide.Step]
    let language: String
    let first: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if first {
                Text(verbatim: language == "en" ? "GiroCrab – first steps" : "GiroCrab – Erste Schritte").font(.system(size: 24, weight: .bold))
                Text(verbatim: language == "en" ? "Ten steps, each one optional after the second." : "Zehn Schritte; ab dem dritten ist jeder freiwillig.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            ForEach(steps) { s in
                HStack(alignment: .top, spacing: 12) {
                    Text("\(s.id)").font(.system(size: 18, weight: .bold)).frame(width: 26, alignment: .trailing)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(s.title(language)).font(.system(size: 13, weight: .semibold))
                        Text((try? AttributedString(markdown: s.body(language))) ?? AttributedString(s.body(language)))
                            .font(.system(size: 10.5))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Spacer()
        }
        .padding(52)
        .frame(width: FinanceReportPage.size.width, height: FinanceReportPage.size.height, alignment: .topLeading)
        .foregroundStyle(.black)
        .background(Color.white)
    }
}
