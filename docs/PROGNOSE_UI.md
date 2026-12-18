# Prognose im Saldo-Diagramm

Teil des oberen Diagramms (keine eigene Kachel): ab heute läuft die Saldo-Linie gestrichelt weiter.

- **Rechnung:** heutiger Kontostand + noch nicht gebuchte wiederkehrende Zahlungen (`recurring_month`, an ihrem Tag)
  − Alltagsausgaben als Tagesdurchschnitt ab morgen. Der Durchschnitt: Konsum-Buchungen (`FlowKind.consumption`)
  der letzten 90 Tage ohne die als wiederkehrend erkannten Buchungen, geteilt durch 90 (`ForecastData.dailySpending`).
  Sparpläne, Kreditraten und Umbuchungen zählen nicht dazu.
- **Streifen:** ±30 % der bis zu einem Tag aufgelaufenen Alltagsausgaben (`bandShare`), wird nach hinten breiter;
  ohne Alltagsausgaben kein Streifen.
- **Reichweite:** 30 / 60 / 90 / 180 Tage (`headerChart.forecastDays`, Standard 90). Bis etwa 3 Monate gut brauchbar,
  darüber nur als Richtung.
- „Heute“ markiert, tiefster erwarteter Stand als Punkt mit Betrag.
- Bedienung: Rechtsklick aufs Diagramm › Prognose (an/aus, Reichweite, Erklärung mit Tagesdurchschnitt), Knopf neben
  der Diagrammart, Menü Ansicht › Prognose. Nur bei Konten, Kontogruppen, „Alle Konten“, nur als Linie.
- Die Startseite (Tiefster Stand, „Kann ich mir das leisten?“) rechnet genauso (90 Tage).
- **Breite:** Griff an der „Heute“-Linie ziehen: der Prognose-Teil wird schmaler oder breiter (10–75 % der Breite,
  `headerChart.forecastShare`, 0 = wahre Länge). Alle Tage bleiben, sie stehen nur enger; die Monate der Prognose
  beschriftet das Diagramm selbst (die Achse nur die Vergangenheit). „Breite zurücksetzen“ in der Leiste darunter.
- **Leiste unter dem Diagramm** („Anzeigen:“): Prognose, Spanne, Tiefster Stand, Reichweite
  (`headerChart.forecastBand`, `headerChart.forecastLowest`).
