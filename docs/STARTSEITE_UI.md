# Startseite „Übersicht“ (HomeView)

Erste Seite beim Start (abschaltbar: „Ansicht anpassen …“ › „Beim Start zeigen“), erreichbar über „⌂ Übersicht“ oben in der Seitenleiste und den ersten Reiter.

- Kacheln auf einem Raster mit 12 Spalten (`HomeGrid`, `HomeGridLayout`), feste Größen: Klein 4×2, Mittel 4×4, Hoch 4×6, Breit 8×4, Groß 8×6, Ganze Breite 12×4. Jede Kachelart bietet nur passende Größen an (`HomeTileKind.sizes`).
- Griff ⠿ verschiebt (Ablegen auf eine andere Kachel), ⋯ bzw. Rechtsklick: Größe, Ausblenden; Ecke ziehen springt auf die nächste erlaubte Größe.
- Kacheln: Verfügbar, Diesen Monat, Tiefster Stand (60 Tage), Neue Umsätze (direkt einordnen, „Alle als gelesen“), Kündigung bald fällig, Diese Woche fällig, Budgets, Hinweise, Vermögen, Notfallmappe, Darlehen, Kann ich mir das leisten?, Jahresrückblick. Mehrere Kacheln einer Art möglich.
- Anordnung als JSON in `home.layout`; „Standard wiederherstellen“ leert sie.
- Daten: `AppModel.loadHomeData` (ein Aufruf über `vaultOffMain`); nur vorhandene Daten, kein neues Schema.
