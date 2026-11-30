import SwiftUI
import GiroCrabCore
#if os(macOS)
import AppKit
#endif

/// The steps of „Dein Steuerjahr“ (docs/STEUER_UI.md): a summary per form first, then checking the
/// suggestions booking by booking, then a list to transfer into ELSTER, and a look at the form.
enum TaxMode: Equatable {
    case summary, review, transfer
    case form(TaxForm)
}

/// Where an area stands: nothing found, bookings still to check, or all checked.
enum TaxStatus: Equatable {
    case empty
    case review(Int)
    case done

    static func of(found: [Int64], reviewed: Set<Int64>, excluded: Set<Int64>) -> TaxStatus {
        guard !found.isEmpty else { return .empty }
        let open = found.filter { !reviewed.contains($0) && !excluded.contains($0) }.count
        return open > 0 ? .review(open) : .done
    }
}

/// One booking in step 2: not yet checked, confirmed (counts), or left out.
enum TaxReviewState { case open, yes, no }

extension TaxForm {
    /// The question in „Was trifft auf dich zu?“; nil for forms that concern nearly everyone.
    var profileQuestion: String? {
        switch self {
        case .n: String(localized: "Ich bin angestellt")
        case .child: String(localized: "Ich habe Kinder")
        case .kap: String(localized: "Ich habe Zinsen oder Dividenden")
        case .v: String(localized: "Ich vermiete")
        case .av: String(localized: "Ich habe einen Riester-Vertrag")
        case .specialExpenses, .provision, .household, .extraordinary: nil
        }
    }

    /// The flat allowance the totals are measured against (single person), if there is one.
    var allowanceCents: Int64? {
        switch self {
        case .n: 123_000
        case .kap: 100_000
        default: nil
        }
    }

    /// A short word on the total against the allowance.
    func allowanceHint(_ total: Int64) -> String? {
        guard let a = allowanceCents, total > 0 else { return nil }
        switch self {
        case .n:
            return total > a
                ? String(localized: "Mehr als der Arbeitnehmer-Pauschbetrag (\(Money.format(a))): Eintragen lohnt sich.")
                : String(localized: "Unter dem Arbeitnehmer-Pauschbetrag (\(Money.format(a))): zählt nur zusammen mit weiteren Werbungskosten.")
        case .kap:
            return total > a
                ? String(localized: "Mehr als der Sparer-Pauschbetrag (\(Money.format(a))): Steuerbescheinigung der Bank prüfen.")
                : String(localized: "Unter dem Sparer-Pauschbetrag (\(Money.format(a))): meist nichts einzutragen.")
        default: return nil
        }
    }
}

extension TaxReportSheet {
    var hiddenForms: Set<TaxForm> { Set(savedHidden.split(separator: ",").compactMap { TaxForm(rawValue: String($0)) }) }
    var reviewed: Set<Int64> { Set(savedReviewed.split(separator: ",").compactMap { Int64($0) }) }

    func status(_ a: TaxArea) -> TaxStatus {
        TaxStatus.of(found: (bookings[a] ?? []).map(\.id), reviewed: reviewed, excluded: excluded)
    }

    func needsReview(_ a: TaxArea) -> Int {
        if case .review(let n) = status(a) { return n }
        return 0
    }

    func formStatus(_ f: TaxForm) -> TaxStatus {
        let found = TaxArea.allCases.filter { $0.form == f }.flatMap { (bookings[$0] ?? []).map(\.id) }
        return TaxStatus.of(found: found, reviewed: reviewed, excluded: excluded)
    }

    func formSum(_ f: TaxForm) -> Int64 { TaxArea.allCases.filter { $0.form == f }.reduce(0) { $0 + sum($1) } }

    func reviewState(_ id: Int64) -> TaxReviewState {
        if excluded.contains(id) { return .no }
        return reviewed.contains(id) ? .yes : .open
    }

    func confirm(_ id: Int64) {
        var set = reviewed
        set.insert(id)
        savedReviewed = set.sorted().map(String.init).joined(separator: ",")
        if excluded.contains(id) { setExcluded(id, false) }
    }

    func confirmAll(_ a: TaxArea) {
        var set = reviewed
        for b in bookings[a] ?? [] where !excluded.contains(b.id) { set.insert(b.id) }
        savedReviewed = set.sorted().map(String.init).joined(separator: ",")
    }

    var categoryLabel: String {
        let names = model.categories.filter { (areas[area] ?? []).contains($0.id) }.map(\.name)
        if names.isEmpty { return String(localized: "Kategorien wählen") }
        let shown = names.prefix(2).joined(separator: ", ")
        return names.count > 2 ? String(localized: "Aus: \(shown) +\(names.count - 2)") : String(localized: "Aus: \(shown)")
    }

    private var openTotal: Int { TaxArea.allCases.filter { !hiddenForms.contains($0.form) }.reduce(0) { $0 + needsReview($1) } }

    // MARK: - Step bar

    var stepBar: some View {
        // iPhone: the three steps one below the other
        sideBySide(compact, spacing: 8).callAsFunction {
            step(1, String(localized: "Was trifft auf dich zu?"), active: profileOpen) {
                Text(profileSummary).foregroundStyle(Theme.secondary)
            } action: { profileOpen = true }
            .capturablePopover(isPresented: $profileOpen, arrowEdge: .bottom) { profile }
            step(2, String(localized: "Vorschläge prüfen"), active: mode == .review || mode == .summary) {
                if openTotal > 0 {
                    Text("\(openTotal) Buchungen warten auf Ja oder Nein").foregroundStyle(Theme.warning)
                } else if bookings.values.allSatisfy(\.isEmpty) {
                    Text("Noch nichts gefunden").foregroundStyle(Theme.secondary)
                } else {
                    Text("Alles geprüft").foregroundStyle(Theme.inflow)
                }
            } action: {
                if let first = TaxArea.allCases.first(where: { !hiddenForms.contains($0.form) && needsReview($0) > 0 }) { area = first }
                mode = .review
            }
            step(3, String(localized: "Übertragen"), active: mode == .transfer) {
                Text("Liste zum Abtippen in ELSTER").foregroundStyle(Theme.secondary)
            } action: { mode = .transfer }
        }
    }

    private var profileSummary: String {
        let yes = TaxForm.allCases.filter { $0.profileQuestion != nil && !hiddenForms.contains($0) }.map(\.title)
        return yes.isEmpty ? String(localized: "nur allgemeine Bereiche") : yes.joined(separator: " · ")
    }

    private func step(_ n: Int, _ title: String, active: Bool, @ViewBuilder detail: () -> some View,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 8) {
                Text("\(n)").appFont(.caption, weight: .bold).foregroundStyle(.white)
                    .frame(width: 20, height: 20).background(Circle().fill(active ? Theme.accent : Theme.tertiary))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).appFont(.callout, weight: .semibold)
                    detail().appFont(.caption).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 9).fill(active ? Theme.accent.opacity(0.08) : Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(active ? Theme.accent : Theme.border))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var profile: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Was trifft auf dich zu?").appFont(.headline)
            ForEach(TaxForm.allCases.filter { $0.profileQuestion != nil }) { form in
                Toggle(isOn: Binding(get: { !hiddenForms.contains(form) }, set: { on in
                    var set = hiddenForms
                    if on { set.remove(form) } else { set.insert(form) }
                    savedHidden = set.map(\.rawValue).sorted().joined(separator: ",")
                })) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(form.profileQuestion ?? "")
                        Text(form.title).appFont(.caption).foregroundStyle(Theme.secondary)
                    }
                }
                .macCheckbox()
            }
            Text("Sonderausgaben, Vorsorge, haushaltsnahe Aufwendungen und außergewöhnliche Belastungen bleiben immer sichtbar.")
                .appFont(.caption).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(width: 320)
    }

    // MARK: - Step 0: summary

    var summary: some View {
        let forms = TaxForm.allCases.filter { !hiddenForms.contains($0) }
        let found = forms.filter { formStatus($0) != .empty }
        let empty = forms.filter { formStatus($0) == .empty }
        return ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: 12)], alignment: .leading, spacing: 12) {
                ForEach(found) { formCard($0) }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Weitere Bereiche – nichts gefunden").appFont(.callout, weight: .semibold)
                    Text(empty.map(\.title).joined(separator: " · ")).appFont(.caption).foregroundStyle(Theme.secondary)
                    Button(showsEmpty ? "ausblenden" : "einblenden") { showsEmpty.toggle() }.macLinkButton().appFont(.caption)
                    if showsEmpty {
                        ForEach(empty) { f in
                            Button(f.title) { area = TaxArea.allCases.first { $0.form == f } ?? area; mode = .review }
                                .macLinkButton().appFont(.caption)
                        }
                    }
                    Text("Passende Buchung? In der Buchungsliste Rechtsklick › „Für die Steuererklärung“.")
                        .appFont(.caption).foregroundStyle(Theme.tertiary).fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
                .background(RoundedRectangle(cornerRadius: 12).fill(Theme.systemSurface))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.border, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
            }
            .padding(16)
        }
    }

    private func formCard(_ f: TaxForm) -> some View {
        let total = formSum(f)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(f.title).appFont(.headline)
                Spacer()
                StatusTag(status: formStatus(f))
            }
            Text(f.subtitle).appFont(.caption).foregroundStyle(Theme.secondary).lineLimit(1)
            Text(Money.format(total)).appFont(.title2, weight: .semibold, monospacedDigit: true).sensitive(.amounts)
            ForEach(TaxArea.allCases.filter { $0.form == f && !(bookings[$0] ?? []).isEmpty }) { a in
                Button {
                    area = a
                    mode = .review
                } label: {
                    HStack {
                        Text("\(a.title) · \(counted(a).count)").lineLimit(1)
                        if needsReview(a) > 0 { Circle().fill(Theme.warning).frame(width: 6, height: 6) }
                        Spacer()
                        Text(Money.format(sum(a))).monospacedDigit().sensitive(.amounts)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .appFont(.callout)
            }
            if let hint = f.allowanceHint(total) {
                Text(hint).appFont(.caption).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button("Formular ansehen") { mode = .form(f) }.macLinkButton().appFont(.caption)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.border))
    }

    // MARK: - Step 3: transfer

    var transfer: some View {
        let forms = TaxForm.allCases.filter { !hiddenForms.contains($0) && formSum($0) != 0 }
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("So überträgst du die Summen: In ELSTER die genannte Anlage öffnen, den Abschnitt suchen und den Betrag eintragen. Die Zeilennummern stehen im amtlichen Vordruck des Jahres.")
                    .appFont(.callout).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
                if openTotal > 0 {
                    Label("Noch \(openTotal) Buchungen ungeprüft – sie zählen mit, bis du Nein wählst.", systemImage: "exclamationmark.circle")
                        .appFont(.callout).foregroundStyle(Theme.warning)
                }
                if forms.isEmpty { Text("Noch nichts zu übertragen.").appFont(.callout).foregroundStyle(Theme.secondary) }
                ForEach(forms) { f in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(f.title).appFont(.headline)
                        ForEach(TaxArea.allCases.filter { $0.form == f && sum($0) != 0 }) { a in
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(a.title).appFont(.callout, weight: .medium)
                                    Text("In ELSTER: \(f.title) › \(a.title)").appFont(.caption).foregroundStyle(Theme.secondary)
                                }
                                Spacer()
                                Text(Money.format(sum(a))).appFont(.callout, weight: .semibold, monospacedDigit: true).sensitive(.amounts)
                                Button("Kopieren") { copy(sum(a)) }.controlSize(.small)
                            }
                            .padding(.vertical, 4)
                            Divider()
                        }
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Theme.card))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.border))
                }
            }
            .padding(16)
            .frame(maxWidth: 760, alignment: .leading)
        }
    }

    func copy(_ cents: Int64) {
        // privacy mode: no amounts leave the app through the clipboard
        guard !AppDefaults.store.bool(forKey: PrivacyMode.enabledKey) else { return }
        let text = String(format: "%.2f", Double(cents) / 100).replacingOccurrences(of: ".", with: ",")
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #else
        UIPasteboard.general.string = text
        #endif
    }

    // MARK: - Look at the form

    func formView(_ f: TaxForm) -> some View {
        let areasOfForm = TaxArea.allCases.filter { $0.form == f }
        let picked = areasOfForm.contains(area) ? area : areasOfForm[0]
        return ScrollView { sideBySide(compact, spacing: 20).callAsFunction {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Button("‹ Zur Zusammenfassung") { mode = .summary }.macLinkButton()
                    Text("· \(f.title) · Formular").foregroundStyle(Theme.secondary)
                }
                .appFont(.caption)
                // a replica of the form's look: every field GiroCrab fills, the chosen one marked
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(f.title).font(.system(size: 16, weight: .bold))
                            Text("\(f.subtitle) · Steuerjahr \(String(year))").font(.system(size: 10)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("Nachbildung zur Orientierung\nmaßgeblich ist der amtliche Vordruck")
                            .font(.system(size: 9)).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
                    }
                    .padding(.bottom, 6)
                    Rectangle().fill(Color.black).frame(height: 2)
                    ForEach(areasOfForm) { a in
                        Button { area = a } label: {
                            HStack(spacing: 0) {
                                Text(a.title).font(.system(size: 11.5, weight: a == picked ? .semibold : .regular))
                                    .padding(.horizontal, 8)
                                Spacer()
                                Text(sum(a) == 0 ? "" : String(format: "%.2f", Double(sum(a)) / 100).replacingOccurrences(of: ".", with: ","))
                                    .font(.system(size: 11.5, weight: a == picked ? .bold : .regular).monospacedDigit())
                                    .padding(.horizontal, 8)
                                    .frame(width: 130, alignment: .trailing)
                                    .frame(maxHeight: .infinity)
                                    .background(a == picked ? Color(hex: 0xFFF1B0) : Color(hex: 0xF5FAF6))
                                    .sensitive(.amounts)
                            }
                            .frame(height: 32)
                            .background(a == picked ? Color(hex: 0xFFF7D6) : Color.white)
                            .overlay(alignment: .bottom) { Rectangle().fill(Color.gray.opacity(0.3)).frame(height: 1) }
                            .overlay { if a == picked { Rectangle().strokeBorder(Color(hex: 0xEAB308), lineWidth: 2) } }
                            .opacity(sum(a) == 0 && a != picked ? 0.5 : 1)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    Text("Die Zeilennummern stehen im amtlichen Vordruck; sie ändern sich jedes Jahr.")
                        .font(.system(size: 9)).foregroundStyle(.secondary).padding(.top, 8)
                }
                .padding(22)
                .foregroundStyle(Color.black)
                .background(Color.white)
                .overlay(Rectangle().strokeBorder(Color.gray.opacity(0.4)))
                .shadow(color: .black.opacity(0.08), radius: 8, y: 3)
                .frame(maxWidth: 640)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(picked.title).appFont(.headline)
                Text(Money.format(sum(picked))).appFont(.title2, weight: .semibold, monospacedDigit: true).sensitive(.amounts)
                Text("In ELSTER: \(f.title) › \(picked.title)").appFont(.caption).foregroundStyle(Theme.secondary)
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(bookings[picked] ?? [], id: \.id) { b in
                            HStack {
                                Image(systemName: excluded.contains(b.id) ? "square" : "checkmark.square")
                                    .foregroundStyle(excluded.contains(b.id) ? Theme.tertiary : Theme.accent)
                                Text("\(DateText.medium(b.bookingDate)) \(b.merchant.name.isEmpty ? b.counterparty : b.merchant.name)")
                                    .lineLimit(1).sensitive()
                                Spacer()
                                Text(Money.format(TaxReport.amount(b, area: picked))).monospacedDigit().sensitive(.amounts)
                            }
                            .appFont(.callout)
                            .foregroundStyle(excluded.contains(b.id) ? Theme.tertiary : Theme.outflow)
                        }
                    }
                }
                .frame(maxHeight: 220)
                Text(picked.explanation).appFont(.caption).foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(8).background(RoundedRectangle(cornerRadius: 8).fill(Theme.systemSurface))
                HStack {
                    Button("Betrag kopieren") { copy(sum(picked)) }
                    Link("Amtlichen Vordruck öffnen ↗", destination: TaxReport.officialForms)
                }
                Text("Öffnet die Formularseite der Finanzverwaltung im Browser.").appFont(.caption2).foregroundStyle(Theme.tertiary)
                Button("Buchungen prüfen …") { area = picked; mode = .review }.macLinkButton().appFont(.caption)
            }
            .padding(14)
            .frame(width: compact ? nil : 340, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.border))
            Spacer(minLength: 0)
        }
        .padding(16)
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

extension TaxReport {
    /// The tax administration's form portal (official forms of every year).
    static let officialForms = URL(string: "https://www.formulare-bfinv.de")!
}

private struct StatusTag: View {
    let status: TaxStatus

    var body: some View {
        switch status {
        case .empty: EmptyView()
        case .done:
            Text("fertig").appFont(.caption2, weight: .semibold).foregroundStyle(Theme.inflow)
                .padding(.horizontal, 6).padding(.vertical, 1).background(Capsule().fill(Theme.inflowBadge))
        case .review(let n):
            Text("\(n) zu prüfen").appFont(.caption2, weight: .semibold).foregroundStyle(Theme.warning)
                .padding(.horizontal, 6).padding(.vertical, 1).background(Capsule().fill(Theme.warning.opacity(0.12)))
        }
    }
}

/// „Ja / Nein“ for one suggested booking in step 2.
struct ReviewChoice: View {
    let state: TaxReviewState
    let yes: () -> Void
    let no: () -> Void

    var body: some View {
        HStack(spacing: 2) {
            choice(String(localized: "Ja"), on: state == .yes, tint: Theme.inflow, action: yes)
            choice(String(localized: "Nein"), on: state == .no, tint: Theme.secondary, action: no)
        }
        .overlay(alignment: .topLeading) {
            if state == .open { Circle().fill(Theme.warning).frame(width: 6, height: 6).offset(x: -8, y: 7) }
        }
        .help(state == .open ? String(localized: "Noch nicht geprüft – zählt mit, bis du Nein wählst") : "")
    }

    private func choice(_ title: String, on: Bool, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).appFont(.caption, weight: on ? .semibold : .regular)
                .foregroundStyle(on ? Color.white : Theme.secondary)
                .padding(.horizontal, 8).padding(.vertical, 2)
                .background(Capsule().fill(on ? tint : Theme.systemSurface))
        }
        .buttonStyle(.plain)
    }
}
