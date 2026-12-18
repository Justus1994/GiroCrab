# Aussehen (DesignSettingsSections, DesignTone.swift)

Einstellungen › Aussehen: **Automatisch**, **Hell** oder **Dunkel** und eine von sechs Akzentfarben (Lila, Meeresblau, Waldgrün, Bordeauxrot, Orange, Sonnengelb).

- Alle Flächen sind neutrales Graphit (`Theme.surfaces`). Farbe hat nur zwei Aufgaben: Der Akzent zeigt, was ausgewählt oder bedienbar ist; die Signalfarbe (`Theme.signal`) zeigt, was eingestellt oder offen ist. Bei Orange und Sonnengelb ist das Signal lila, sonst orange.
- Jeder Akzent hat eigene Töne für Hell und Dunkel (`DesignAccent`): `fill` mit `onFill` für Knöpfe, `line` für Linien und Links, `selection` für die gewählte Zeile. Text erreicht überall mindestens 4,5:1 (`ColorDesignTests`).
- Frühere Designs werden beim ersten Start einmal übertragen (`DesignMigration`): Hell/Dunkel bleibt, die Farbe wird dem nächsten Akzent zugeordnet. Ein eigenes Design bleibt gespeichert (`appearance.custom`), wird aber nicht mehr angeboten.

## Einstellungsfenster auf dem Mac (MacSettingsView)

Links eine Leiste mit Suchfeld und sechs Bereichen: Allgemein, Aussehen, Buchungen, Banken, Dokumente, Sicherheit. Jede Einstellung hat genau einen Platz. Größere Themen öffnen als Seite ihres Bereichs: Updates (Allgemein), Händler (Buchungen), Externe Analyse (Sicherheit). Die Suche findet den Namen einer Einstellung und verwandte Wörter (`SettingsHit`).

**Abstände** (Eng, Normal, Weit) gilt für Buchungsliste und Seitenleiste zusammen. Auf iPhone und iPad bleiben die bisherigen Reiter.

## Menüs auf dem Mac (MainCommands.swift)

Das Menü ist zum Tun da, eingestellt wird im Einstellungsfenster. **Ansicht** enthält die Reiter (⌘1 bis ⌘5), Seitenleiste, Infobereich, Privatmodus, Schriftgröße und Symbolleiste. **Verwalten** öffnet die Listen, die man pflegt: Konten und Gruppen, Kategorien, Regeln, Tags, wiederkehrende und doppelte Buchungen.
