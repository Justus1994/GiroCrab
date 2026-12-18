# Notfallmappe (EmergencyFolderView)

Eigene Seite: Seitenleiste › Dokumente › „Notfallmappe“ (mit „!“, wenn älter als ein Jahr) und Kachel auf der Übersicht.

- Zehn Register wie ein Ordner (`EmergencyRegister`): Persönliches & Vertrauenspersonen, Konten & Karten, Depots & Vermögen,
  Versicherungen, Verträge & Abos, Kredite, Daueraufträge, Wohnung & Immobilie, Digitales Erbe, Wichtige Dokumente.
  Konten, Verträge (Versicherungen am Namen erkannt) und Daueraufträge kommen aus GiroCrab; eigene Einträge und Vorschläge
  (z. B. Testament, Vorsorgevollmacht) kommen dazu.
- Je Eintrag: Haken „geprüft“, Hinweis für Angehörige, bei Konten/Verträgen/Daueraufträgen „Im Notfall: sofort melden ·
  weiterlaufen lassen · kündigen · prüfen“. Je Register ein freier Hinweis. Fortschritt „x von 10 Registern ausgefüllt“.
- „Was zuerst tun“: feste Liste für Angehörige, auch im PDF.
- „Als PDF sichern …“: Deckblatt, Register, „Was zuerst tun“; auf Wunsch mit Passwort (PDFKit). Danach gilt die Mappe als
  aktualisiert (`emergency.updated`) und GiroCrab merkt sich die Einträge, um beim nächsten Mal „Neu / Weggefallen“ zu zeigen.
- Gespeichert als JSON in der verschlüsselten Einstellung `emergency.data` (kein Schema); der frühere Hinweistext
  (`emergency.notes`) wird zum Hinweis von Register 1. Keine PINs oder Passwörter.
- Noch nicht: Belege an Einträge hängen.
