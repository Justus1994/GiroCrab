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
