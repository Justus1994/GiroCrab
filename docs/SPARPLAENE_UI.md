# Sparpläne & Perks: Blick in die Zukunft und Sparquote

Unter dem Raster der Sparpläne (`InvestmentDashboardView.swift`, `SavingsOutlook.swift`):

- **Blick in die Zukunft:** heutiger Wert der Depots (ohne Sachwerte) plus die monatliche Sparrate,
  monatlich verzinst mit einer angenommenen Rendite. Regler für Rendite (0–10 %), Sparrate und Jahre
  (1–40); Rendite und Jahre bleiben gespeichert, die Sparrate beginnt bei der Summe der aktiven Pläne.
  Gestrichelt der angenommene Wert, durchgezogen das Eingezahlte. Immer mit „Annahme, keine Garantie“.
- **Sparquote:** investierter Anteil der Einnahmen je Monat (letzte 12 Monate), der laufende Monat farbig.
- Beträge `.sensitive(.amounts)`.
