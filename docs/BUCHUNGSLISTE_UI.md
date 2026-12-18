# Buchungsliste (UI-Aufbau)

Diese Seite beschreibt die Buchungsliste im Hauptfenster (`BookingStreamView`, `DayHeader`, `DayCardRow`, `BookingRow` in
`GiroCrabApp/Sources/GiroCrabUI/BookingListView.swift`). Auf macOS stehen **Standard**, **Großzügig** und **Kompakt**
unter Einstellungen › Aussehen › Abstände (Weit, Normal, Eng) zur Wahl. Standard bleibt zweizeilig und zeigt die Details im Inspektor. Großzügig zeigt die Details
unter jeder Buchung. Kompakt klappt die Details für die ausgewählte Buchung auf.

## Grundprinzip

Die Liste liest sich wie eine Tabelle: Jeder Tag beginnt mit einem grauen Band, die Zeilen darunter stehen auf einer gemeinsamen
Fläche mit feinen Trennlinien, und zwischen den Tagen gibt es keinen Abstand. Links stehen Signet und Buchungstext, rechts der Betrag.

## Kopfbereich (macOS)

Der feste Kopf über der Liste (`StreamHeaderCard`) liegt auf derselben Fläche wie die Liste. Er zeigt Titel, Kontostand, den Stand nach vorgemerkten Buchungen und die Kennzahlen in einer Zeile.

| Element | Verhalten |
| --- | --- |
| Ansicht | Der Knopf rechts (`HeaderViewButton`) öffnet die Wahl: Verlauf, Monate, Anteile oder Aus, dazu Vorschau, Budgets und Cashflow. |
| Verlauf | Linie in der Akzentfarbe, die Vorschau gestrichelt. Ein Punkt markiert den tiefsten erwarteten Stand, der Wert steht links neben „Ansicht“. |
| Anteile | Der Ring wächst mit dem Kopfbereich, die Beschriftung wächst mit (`PieScale`). |
| Filterzeile | Feste Plätze, damit nichts springt: Zeitraum, Filter, Alle/Ohne Kategorie, Alle/Geprüft/Ungeprüft. Was gesetzt ist, trägt die Signalfarbe. |

## Tagesüberschrift (`DayHeader`)

| Element | Inhalt |
| --- | --- |
| Band | `Theme.dayBand`, oben und unten eine Trennlinie |
| Links | „Heute, …“ / „Gestern, …“ / Wochentag und Datum, halbfett in `Theme.secondary` |
| Rechts | „Saldo …“: Kontostand am Ende des Tages (nur mit Einstellungen › Buchungen › Saldo in der Buchungsliste anzeigen und einer Kontoauswahl, #577) |
| Markierter Tag | Der Tag, auf den der Marker im Saldo-Diagramm zeigt: Akzentfarbe statt Grau (#593) |

## Buchungszeile (`BookingRow`)

| Element | Anzeige auf dem Mac |
| --- | --- |
| Buchungsdatum | Im Tageskopf. In Ansichten ohne datierten Tageskopf steht das Datum in der Buchungszeile, etwa in „Kompakt“ oder „Neue Umsätze“. |
| Betrag | Rechtsbündig. Die Spalte reserviert 136 pt bei Standardschrift, mit `textScale` skaliert. Sehr lange Beträge erweitern die Spalte der einzelnen Zeile. |
| Kategorie | In Standard und Großzügig rechts oberhalb der Symbole. Der vollständige Kategoriename bleibt sichtbar und der Klick öffnet die Kategorieauswahl. Kompakt zeigt die Kategorie links neben den Symbolen, wenn der vollständige Name hineinpasst. |
| Symbole | Feste Plätze für Vormerkung, Notiz und Geprüft-Status in allen drei Dichten. Beleg, Wiederkehr, Aufteilung und Erstattung stehen beim Händler. |
| Verwendungszweck | Im Textbereich. Standard kürzt ihn bei Platzmangel. Großzügig zeigt die Details unter der Zusammenfassung. |

### Aufgeklappte Details

Auf dem Mac stehen die Detailfelder in ihrer Reihenfolge nebeneinander und nutzen die verfügbare Breite.
Passt das nächste Feld nicht mehr daneben, beginnt es in einer neuen Zeile. Ein Wert kann umbrechen,
wenn sein Feld breiter als die gesamte Zeile ist. In der aufgeklappten Kompaktzeile steht der Verwendungszweck
unter dem Händlernamen und die Kategorie im Zeilenkopf. Bei wenig Platz öffnet das Kategoriesymbol die Auswahl. Amazon-Gutschriften zeigen den Block
„Erstattung zu“ in der Buchungsliste, wenn die zugehörige Bestellung Artikeldaten enthält.

### Zeilenfarben

| Fall | Hintergrund |
| --- | --- |
| Zeile | `Theme.row` (weiß / dunkles Graphit) |
| Vorgemerkt (noch nicht gebucht) | Breite Schrägstreifen (`PendingHatch`, `Theme.pendingStripe`) über der Zeilenfarbe, dazu Uhr-Symbol, gestricheltes Signet und gestrichelter Betragsrahmen |
| Ausgewählt | `Theme.selection` darüber |

### Saldo

Der Saldo steht einmal pro Tag in der Tagesüberschrift. Den Zwischensaldo nach einer einzelnen Buchung nennt der Tooltip
des Betrags („Saldo nach dieser Buchung: …“). Die Dichte Kompakt hat keine Tagesüberschriften und zeigt den Zwischensaldo
deshalb weiter neben dem Betrag. Bei schmaler Buchungsspalte liest man den Zwischensaldo im Tooltip des Betrags.
Die Kompaktzeile bekommt dafür keine zusätzliche Zeile. iOS hat keine Tooltips und zeigt den Saldo in allen Dichten unter dem Betrag.

## Problem melden (Redaktion)

| Element | Modifier |
| --- | --- |
| Name, Verwendungszweck, Gegenkonto, Bestellnummer | `.sensitive()` |
| Betrag, Saldo (Zeile und Tag) | `.sensitive(.amounts)`; Tooltip über `redaction.masking(…, .amounts)` |
| Kategorie-Etikett | `.sensitive(.labels)`; Tooltip über `redaction.masking(…, .labels)` |
| Datum, Tagesüberschrift | sichtbar |

Prüfen: `swift run GiroCrabMac --demo-seed --redact --screenshot /tmp/r.png` und `--redact=labels`.
