# Auswertung

Reiter **Auswertung** neben *Alle Buchungen · Alltag & Konsum · Sparpläne & Perks* (macOS,
`AnalysisView.swift`, Berechnung in `AnalysisData.swift`). Er ersetzt die Buchungsliste, solange er
gewählt ist; die Seitenleiste bestimmt weiter, welche Konten einfließen (alle, eine Gruppe, eine Bank
oder ein Konto). Der Buchungs-Inspektor ist in dieser Ansicht ausgeblendet.

## Inhalt

| Bereich | Verhalten |
|---|---|
| Kopf | Ausgaben oder Einnahmen; Zeitraum (dieser/letzter Monat, dieses/letztes Jahr); Vergleich mit der Vorperiode oder dem Vorjahr. Die Wahl bleibt gespeichert. |
| Pfad | „Alle Ausgaben › Lebensmittel“ – jeder Teil führt zurück auf seine Ebene. |
| Ring | Kategorien der aktuellen Ebene nach Betrag. Ein Klick hebt einen Teil hervor und zeigt Betrag, Vergleichswert und – bei Unterkategorien – „Unterkategorien ›“. |
| Tabelle | Kategorie, Betrag, Anteil, Veränderung (▲ mehr / ▼ weniger). Ein Klick auf eine Zeile mit Unterkategorien öffnet die nächste Ebene. |
| 12 Monate | Monatssummen der gewählten Richtung; die Monate des Zeitraums sind farbig. |
| PDF | „Als PDF sichern …“: A4-Seite mit Ring, Tabelle, Zeitraum, Vergleich und Erstellungsdatum. |

## Regeln

- Ruhig: eine Akzentfarbe, Kategoriefarben nur im Ring und als kleine Marke in der Tabelle.
- Mehr Ausgaben als im Vergleich: Warnfarbe; mehr Einnahmen: grün. Pfeil und Zahl tragen dieselbe
  Information wie die Farbe.
- Beträge `.sensitive(.amounts)`, Kategorienamen `.sensitive(.labels)`.
- Nur Euro-Beträge (wie die Kategoriesummen der Seitenleiste); Buchungen ohne Kategorie erscheinen nicht.

## Haushaltsrechnung bei einer Kategorie für alles

Liegt alles unter einer Kategorie („1.0 Buchungen“ mit „1.1 Einnahmen“ und „1.2 Ausgaben“), schlüsseln „GuV“ und „Für die Bank“ nach den Unterkategorien auf (`HouseholdStatement.make`). Geldeingänge in Ausgaben-Kategorien stehen als „Erstattungen“, Umbuchungen zählen auch dort nicht.

## Haushaltsbuch

Die Auswertung hat Reiter wie eine Tabellenkalkulation (`AnalysisTabs.swift`). Sie bleiben beim Scrollen stehen. Links: Haushaltsbuch (Vorgabe) · je Person ein Reiter · Diagramme · Händler · angeheftete Händler. Rechts: Ausgaben · Einnahmen · GuV · Für die Bank. Der offene Reiter steht in `analysis.tab`; ein angehefteter Händler nur mit seiner Nummer, der Name bleibt im Tresor.

### Was zählt

- „Zählt mit:“ Girokonten (Vorgabe), Sparkonten & Depots, Kredite, Bargeld (`BookAccounts`, `analysis.book.accounts`). Es gilt zusätzlich zu den Konten, die links angekreuzt sind. Passt beides nicht zusammen, zählen die angekreuzten Konten und ein Hinweis sagt es.
- Ohne Sparkonten ist Geld dorthin kein Posten. Es steht nur im Kontoabgleich.
- Nur Euro; andere Währungen nennt ein Hinweis. Umbuchungen zählen nicht.

### Tabelle (`MonthMatrixView`, Berechnung in `MonthMatrix.swift`)

- Bereiche: Einnahmen, Fixkosten, flexible Kosten, Sparen & Investieren, darunter „Übrig“. Alle lassen sich ein- und ausrollen; die Wahl bleibt gespeichert. Reihenfolge wie in der Seitenleiste.
- Einnahmen stehen pro Person, darunter nach Art. Lohn, Kindergeld, Elterngeld, Wohngeld und ähnliche Leistungen werden aus Text und Kategorie der Buchung erkannt (`MonthClassifier.incomeKind`), sonst gilt die Kategorie.
- Fix oder flexibel wird am Namen der Kategorie erkannt. Ein Rechtsklick auf die Zeile ändert es; die Wahl liegt im Tresor (`analysis.cost_kinds`).
- Orange: nur flexible Kosten, die deutlich über einem üblichen Monat liegen. Ein Klick auf einen Betrag zeigt die Buchungen.
- Die Spalte Budget erscheint nur, wenn es Budgets gibt; ein Bereich hat nur dann eines, wenn alle seine Kategorien eines haben.
- Farbpunkt je Kategorie und Person (`BookPalette`): dieselbe Farbe in Tabelle, Diagrammen und Excel, Fixkosten kräftig, flexible Kosten hell.

### Kontoabgleich (`AccountCheck`, `BookCheck`)

- Der Kern kennt nur den letzten Stand der Bank, und der Verlauf wird von ihm aus rückwärts gerechnet. Eine fehlende Buchung fällt darin nicht auf. Deshalb merkt sich die App nach jedem Abruf den Stand je Konto und Monat (`BankBook`, Tresor: `analysis.bank_balances`).
- Geprüft wird zwischen zwei gemerkten Ständen: ✓ passt, orange der Unterschied, · noch kein Stand. Frühere Stände trägt man mit einem Klick aus dem Kontoauszug ein. „Passt so“ nimmt einen Unterschied an, solange er gleich bleibt.
- Buchungen vom Tag des Abrufs, die erst danach kamen, gelten nicht als Unterschied.
- Nur Konten, deren Stand die Summe ihrer Buchungen ist (keine Kreditkarten, Depots und Kredite).

### Diagramme (`BookCharts.swift`)

- Kästen wie auf der Übersicht (`TileBoard`, gemeinsam mit `HomeView`): am Griff verschieben, an der Ecke vergrößern, „Anpassen“ blendet sie ein und aus. Anordnung in `analysis.charts.layout`.
- Einnahmen nach Quelle, alle Kosten, fix und flexibel je Person, nur Fixkosten, nur flexible Kosten, Kosten je Monat, beide nach Kategorie, wer trägt wie viel, Verlauf. In gemeinsamen Ringen trennt eine breite Lücke fix und flexibel.
- „Wer trägt wie viel?“ zählt, von wessen Konto bezahlt wurde. Gemeinsame Konten lassen sich nach Einzahlungen, zu gleichen Teilen oder mit festem Anteil aufteilen oder als „Gemeinsam“ zeigen (Tresor: `analysis.shared_accounts`).

### Händler (`MerchantsView.swift`)

- Suche, Jahressumme, Durchschnitt, teuerster Monat, Anteil je Person, Balken und Buchungen; bei verbundenem Amazon-Konto die Bestellungen. Hier zählen alle links angekreuzten Konten.
- „Als Reiter anheften“ gibt einem Händler einen eigenen Reiter (Tresor: `analysis.pinned_merchants`).

### Ausgabe

- „Als PDF sichern …“: Tabelle, Diagramme oder Händler, wie sie gerade zu sehen sind, auf einer A4-Seite.
- „Nach Excel …“ (`MonthWorkbook`, `XLSXFile`, ohne Fremdbibliothek): Haushaltsbuch mit Formeln auf das Blatt „Buchungen“, je Person ein Blatt, Diagramme, Händler und Amazon. Texte aus Buchungen werden nie zu Formeln.
- Beide Ausgaben sind im Privatmodus und bei gesperrtem Tresor aus.

Demo: `--demo-seed --demo-small --demo-year --view haushaltsbuch` (auch `diagramme`, `haendler`).
