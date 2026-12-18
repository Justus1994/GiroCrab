# Startseite „Übersicht“ (HomeView)

Erste Seite beim Start (Einstellungen › Allgemein › „Beim Start zeigen“), erreichbar über den ersten Reiter oben.

- Kästen auf einem Raster mit 12 Spalten (`HomeGrid`, `HomeGridLayout`). Jede Art bietet nur passende Größen an (`HomeTileKind.sizes`).
- Verschieben am Griff ⠿: Die anderen Kästen machen sofort Platz, ein gestrichelter Rahmen zeigt das Ziel. Die Ecke unten rechts ändert die Größe und springt auf die nächste erlaubte.
- „Anpassen“ blendet Kästen ein und aus und stellt den Standard wieder her.
- Standard: Verfügbar (Kontostand, Prognose und tiefster Stand), Monat, Zu erledigen, Als Nächstes, Budgets. Dazu wählbar: Vermögen, Darlehen, Kann ich mir das leisten?, Jahresrückblick. Jede Art gibt es einmal.
- Anordnung als JSON in `home.layout`. Arten früherer Versionen gehen in ihrem neuen Kasten auf (`HomeTileKind.merged`).
- Daten: `AppModel.loadHomeData` (ein Aufruf über `vaultOffMain`), kein eigenes Schema.
