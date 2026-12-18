# Steuer-Jahresübersicht

Blatt aus der Auswertung („Für die Steuer …“, `TaxReport.swift`).

- Jahr wählen (Standard: Vorjahr). Bereiche: Werbungskosten, Spenden, Handwerker & Haushalt,
  Versicherungen, Kapitalerträge – je mit kurzem Hinweis (Anlage, Besonderheit).
- Je Bereich wählt man die Kategorien (Menü „Kategorien: n“, mit Unterkategorien); beim ersten Öffnen
  schlägt GiroCrab Kategorien nach ihrem Namen vor. Die Wahl bleibt gespeichert.
- Die Buchungen des Bereichs stehen mit Häkchen da; abgehakte zählen nicht und bleiben es.
- Export: PDF mit den Summen je Bereich, CSV mit jeder Buchung (Bereich, Datum, Empfänger, Zweck, Betrag),
  zum Abtippen in ELSTER. Keine Übertragung an ELSTER.
- Deutlicher Hinweis: keine Steuerberatung, das Finanzamt entscheidet.

## Dein Steuerjahr (Zusammenfassung und Schritte)
- Start mit Karten je Anlage: Summe, Bereiche mit Anzahl, Zustand („fertig“ / „n zu prüfen“), Hinweis zum
  Arbeitnehmer- bzw. Sparer-Pauschbetrag, „Formular ansehen“. Anlagen ohne Funde in einer grauen Karte.
- Schritt 1 „Was trifft auf dich zu?“ blendet Anlage N, Kind, KAP, V, AV aus (`tax.hiddenForms`).
- Schritt 2 „Vorschläge prüfen“: je Buchung Ja / Nein (`tax.reviewed`, `tax.excluded`); ungeprüfte zählen mit.
- Schritt 3 „Übertragen“: je Bereich „In ELSTER: Anlage › Bereich“, Betrag, „Kopieren“.
- „Formular ansehen“: Nachbildung der Anlage mit allen Bereichen, der gewählte gelb markiert; rechts die Buchungen,
  Erklärung, „Betrag kopieren“, „Amtlichen Vordruck öffnen ↗“ (Formularseite der Finanzverwaltung im Browser).
  Zeilennummern werden nicht erfunden: sie stehen im amtlichen Vordruck des Jahres.
- Eine Buchung zählt nur in einem Bereich (der erste in Formularreihenfolge).
- Ist das Vorjahr leer, zeigt die Seite einmalig das laufende Jahr.
