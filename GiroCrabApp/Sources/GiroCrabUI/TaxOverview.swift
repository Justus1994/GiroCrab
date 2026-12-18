import SwiftUI
import GiroCrabCore
#if os(macOS)
import AppKit
#endif

/// The views of „Dein Steuerjahr“ (docs/STEUER_UI.md): a summary of the user's own assignments, the
/// bookings of a post to look through, and the sums to export. Preparation only, no tax advice (#2291).
enum TaxMode: Equatable {
    case summary, review, transfer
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

extension TaxReportSheet {
    /// No profile questions any more (#2291: no advice which forms apply): every form is shown.
    var hiddenForms: Set<TaxForm> { [] }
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
            step(1, String(localized: "Buchungen durchsehen"), active: mode == .review || mode == .summary) {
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
            step(2, String(localized: "Summen und Export"), active: mode == .transfer) {
                Text("Summen je Posten, als PDF oder CSV").foregroundStyle(Theme.secondary)
            } action: { mode = .transfer }
        }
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
            Spacer(minLength: 0)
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
                Text("Die Summen deiner zugeordneten Buchungen je Posten – für die eigene Erklärung oder deine Steuerberatung. Ob und wo etwas eingetragen wird, entscheidest du.")
                    .appFont(.callout).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
                if openTotal > 0 {
                    Label("Noch \(openTotal) Buchungen ungeprüft – sie zählen mit, bis du Nein wählst.", systemImage: "exclamationmark.circle")
                        .appFont(.callout).foregroundStyle(Theme.warning)
                }
                Link("Amtliche Vordrucke der Finanzverwaltung ↗", destination: TaxReport.officialForms).appFont(.caption)
                if forms.isEmpty { Text("Noch nichts zu übertragen.").appFont(.callout).foregroundStyle(Theme.secondary) }
                ForEach(forms) { f in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(f.title).appFont(.headline)
                        ForEach(TaxArea.allCases.filter { $0.form == f && sum($0) != 0 }) { a in
                            HStack {
                                Text(a.title).appFont(.callout, weight: .medium)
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
