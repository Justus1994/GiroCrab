# Seitenleiste: Blöcke verschieben (SidebarBlock)

Am Mac stehen hier nur die Blöcke Zahlungen, Konten, Dokumente und Kategorien in der
Reihenfolge des Nutzers. Über jedem Kopf liegt eine feine Linie; unter dem Mauszeiger zeigt sie zwei kurze Striche: auf einen
anderen Kopf ziehen, der Block steht dann darüber (blaue Linie zeigt das Ziel). Rechtsklick auf einen Kopf: „… nach oben“, „… nach unten“,
„Reihenfolge zurücksetzen“. Gespeichert in `sidebar.blockOrder`; die frühere Einstellung nur für „Kategorien“
(`sidebar.categoriesPlacement`) wird einmal übernommen. Einträge innerhalb der Kategorien verschiebt man wie bisher.

„Konten“ ist Überschrift und Wurzel des Kontenbaums in einer Zeile: Klick zeigt alle Buchungen, rechts steht die Summe.
„•••“ hinter „Konten“ und „Kategorien“ sammelt Sortieren, Anlegen und Bearbeiten. Symbole sind grau; eigene Farben lassen
sich in den Einstellungen einschalten (`sidebar.coloredSymbols`). Ein kleiner blauer Punkt hinter dem Namen heißt: Neues;
die Anzahl steht im Tooltip. Gruppensummen sind nur rot, wenn sie auch ohne Kredite negativ sind.
„Lastschriften“ (eigene Einzüge) ist ausgeblendet, bis man es in den Einstellungen einschaltet (`sidebar.showsDirectDebits`).
Unter „Dokumente“ stehen „Kontoauszüge & Bankpost“ (nach Konto gruppiert) und „Belege“; beide nutzen `DocumentsView`.

Jede Kategorie trägt am Mac ein Schild mit ihrem Zeitraum (`CategoryPeriodTag`): M Monat, Q Quartal, J Jahr, G gesamt,
T Tage, E eigener. V heißt verschieden: Eine Unterkategorie hat einen anderen Zeitraum, die Summe addiert dann jede
in ihrem eigenen. Verweilen oder Klicken öffnet `CategoryPeriodPicker` nach unten. Der Schalter „für alle Unterkategorien“
zählt alles darunter im gewählten Zeitraum; die eigenen Zeiträume bleiben gespeichert. Bei Einnahmen lässt sich der
Anfangsbestand des Zeitraums mitzählen; er steht dann als kleine Zeile darunter. Das Fenster rechnet ihn vor (Stand, Einnahmen, Zusammen). Er umfasst nur Konten, deren Stand sich aus Buchungen ergibt, also keine Depots und Kredite. Die Flächen zum Verschieben der Kategorien lassen das Schild frei, sonst erreicht die Maus es nicht. Leere Kategorien sind blasser.
