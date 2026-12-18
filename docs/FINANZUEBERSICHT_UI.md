# Finanzübersicht für die Bank

Blatt aus der Auswertung („Für die Bank …“, `FinanceReport.swift`): eine eigene Aufstellung für Kredit,
Baufinanzierung oder Wohnungssuche, als PDF.

- Zeitraum 12 Monate, 2 oder 3 Jahre: je 12-Monats-Fenster bis heute der Durchschnitt pro Monat für
  Einnahmen, Lebenshaltung (Konsum), Sparen und Investieren und „frei verfügbar“; dazu der Durchschnitt.
  Fenster ohne Buchungen fallen weg.
- Konten wie in der Seitenleiste gewählt; Vermögen und Schulden (Guthaben, Depots, Sachwerte, Kredite) abschaltbar.
- Freitext „Hinweise für die Bank“ (z. B. Einmalzahlungen).
- Oben und unten klar als eigene Aufstellung gekennzeichnet, nie wie ein Bankdokument; keine Händler, keine IBAN.
- Vorschau und Seite `.sensitive([.personal, .amounts])`; nur Euro-Beträge (#569).
