# iPhone und iPad

**iPad** wie der Mac: Seitenleiste immer offen, Inspektor standardmäßig aus (Buchung als Blatt), Reiter Übersicht ·
Buchungen · Sparpläne · Auswertung · Steuer (`TopTabBar`), voller Kopfbereich mit Prognose, Kacheln. Übersicht-Raster passt
sich der Breite an (`HomeGridLayout.columns`: unter 1100 pt zwei Kacheln je Zeile, unter 560 pt eine).

**iPhone** kompakt:
- Reiter nur **Übersicht · Buchungen · Sparpläne**; Auswertung und Steuer bleiben Mac/iPad.
- Übersicht bleibt anpassbar (verschieben, Größe), jede Kachel über die volle Breite.
- Kopfbereich kompakt (eine Zeile Ausgaben · Einnahmen · Übrig, Diagramm ohne Prognose).
- **Neue Umsätze wischen** (`NewBookingsSwipeList`): rechts = passt (gesehen), links = Kategorie: Blatt mit den
  5 meistbenutzten Kategorien derselben Seite (Ausgabe/Einnahme, nur ohne Unterkategorien,
  `NewBookingsSwipe.frequentCategories`) und „Alle Kategorien“; danach fragt die App „künftig immer so?“
  (`CategoryRulePrompt`). Ein Tipp auf die Buchung öffnet ihre Details.
- „Mehr“-Menü (•••) › Ansicht: Liste/Tabelle, Kopfbereich, Prognose.
