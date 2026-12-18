#if os(macOS)
import SwiftUI
import GiroCrabCore

/// The Mac's booking inspector: one row per topic with its value on the right; what offers more opens below its
/// row and keeps that state. Design page: `docs/INSPEKTOR_UI.md`.
struct MacBookingInspector: View {
    @Environment(AppModel.self) private var model
    let booking: Booking
    @AppStorage("inspector.categoryGridOpen") private var categoryOpen = false
    @AppStorage("inspector.tagsOpen") private var tagsOpen = false
    @AppStorage("inspector.documentsOpen") private var documentsOpen = false
    @AppStorage("inspector.bankDataOpen") private var bankOpen = false
    @AppStorage("inspector.salaryOpen") private var salaryOpen = false
    @State private var query = ""
    @State private var showsAllCategories = false
    @State private var dropTargeted = false
    @FocusState private var tagFocused: Bool
    @FocusState private var searchFocused: Bool

    private var showsCategories: Bool { categoryOpen || booking.categoryId == nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ReceiptCard(booking: booking, includesControls: false)
            actions.padding(.horizontal, ViewLayout.sectionInset).padding(.bottom, 12)
            Divider()
            checkedRow
            Divider()
            categorySection
            Divider()
            tagSection
            Divider()
            if booking.amountCents > 0 {
                row("Gehalt / Rente", open: $salaryOpen) {
                    Text(booking.isSalary ? "Ja" : "Nein")
                }
                if salaryOpen { SalaryCard(booking: booking, showsTitle: false) }
                Divider()
            }
            recurringRow
            Divider()
            if booking.refundMarker != "none" {
                RefundLinksCard(booking: booking)
                Divider()
            }
            documentSection
            Divider()
            merchantRow
            Divider()
            row("Bankdaten", open: $bankOpen) { EmptyView() }
            if bankOpen { RawDataCard(booking: booking, embedded: true) }
        }
        .onAppear(perform: claimTagFocus)
        .onChange(of: booking.id) { query = ""; tagFocused = false; searchFocused = false; showsAllCategories = false; claimTagFocus() }
        .onChange(of: model.pendingTagFocus) { _, _ in claimTagFocus() }
    }

    // MARK: Rows

    private func row<Value: View>(_ title: LocalizedStringKey, open: Binding<Bool>, locked: Bool = false,
                                  @ViewBuilder value: @escaping () -> Value) -> some View {
        // `locked`: always open; not `.disabled`, that would pale the row that matters most
        Button { if !locked { open.wrappedValue.toggle() } } label: {
            InspectorRowLabel(title: Text(title), symbol: open.wrappedValue || locked ? "chevron.up" : "chevron.down", value: value)
        }
        .buttonStyle(.plain)
        .accessibilityValue(open.wrappedValue || locked ? Text("aufgeklappt") : Text("zugeklappt"))
    }

    private var actions: some View {
        let blocked = model.splitBlockReason(for: booking)
        // one below the other where the texts do not fit side by side
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { actionButtons(blocked) }
            VStack(spacing: 6) { actionButtons(blocked) }
        }
        .appFont(.callout)
    }

    @ViewBuilder private func actionButtons(_ blocked: String?) -> some View {
        Button { model.openSplit(booking) } label: {
            InspectorActionLabel(title: "Aufteilen …", symbol: "arrow.triangle.branch")
        }
        .disabled(blocked != nil)
        .help(blocked ?? (booking.splitCount > 0 ? String(localized: "Aufteilung bearbeiten …") : ""))
        .buttonStyle(.plain)
        Button { model.openRuleEditor(from: booking) } label: {
            InspectorActionLabel(title: "Regel erstellen", symbol: "wand.and.stars")
        }
        .help("Regel für diesen Händler erstellen …")
        .buttonStyle(.plain)
    }

    private var checkedRow: some View {
        Toggle(isOn: Binding(get: { booking.checked }, set: { model.setChecked($0, for: booking) })) {
            HStack(spacing: 8) {
                Text("Geprüft").foregroundStyle(Theme.secondary)
                if booking.isPending {
                    Text("Vorgemerkt").appFont(.caption2, weight: .medium).foregroundStyle(Theme.warning)
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Theme.warning.opacity(0.16)))
                }
                Spacer(minLength: 0)
            }
        }
        .toggleStyle(.switch).controlSize(.mini)
        .appFont(.callout)
        .padding(.horizontal, ViewLayout.sectionInset)
        .frame(minHeight: 34)
        .help("Als geprüft markieren (⇧⌘U)")
    }

    // MARK: Category

    private var categorySection: some View {
        VStack(alignment: .leading, spacing: 0) {
            row("Kategorie", open: $categoryOpen, locked: booking.categoryId == nil) {
                Text(booking.categoryId == nil ? model.uncategorizedLabel : booking.categoryName)
                    .fontWeight(booking.categoryId == nil ? .semibold : .regular)
                    .foregroundStyle(booking.categoryId == nil ? Theme.signal : Theme.text)
                    .sensitive(.labels)
                    .help(redactedPath)
            }
            if showsCategories {
                VStack(alignment: .leading, spacing: 8) {
                    PillSearchField(placeholder: "Kategorie suchen …", text: $query, focused: $searchFocused)
                        .sensitive(.labels)
                        .onSubmit { if let first = offered.first, !query.isEmpty { assign(first) } }
                        .onKeyPress(.escape) { query = ""; searchFocused = false; model.focusListToken &+= 1; return .handled }
                    // a fixed height: searching never moves the rows below
                    ScrollView {
                        TagFlow {
                            ForEach(offered, id: \.id) { c in
                                CategoryPill(category: c, chosen: c.id == booking.categoryId) { assign(c) }
                            }
                            if query.isEmpty {
                                Button("Alle …") { showsAllCategories = true }
                                    .buttonStyle(.plain)
                                    .appFont(.caption, weight: .medium).foregroundStyle(Theme.secondary)
                                    .padding(.horizontal, 6).padding(.vertical, 4)
                                    .capturablePopover(isPresented: $showsAllCategories, arrowEdge: .bottom) {
                                        BookingCategoryPicker(booking: booking) { showsAllCategories = false }.environment(model)
                                    }
                            } else if offered.isEmpty {
                                Text("Nichts gefunden").appFont(.caption).foregroundStyle(Theme.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: 84 * textScale)
                    if let s = model.categorySuggestion, s.bookingId == booking.id,
                       let c = model.categories.first(where: { $0.id == s.categoryId }) {
                        CategorySuggestionBox(booking: booking, suggestion: s, category: c)
                    }
                }
                .padding(.horizontal, ViewLayout.sectionInset).padding(.bottom, 10)
            }
            if !booking.parts.isEmpty {
                SplitPartList(booking: booking).padding(.horizontal, ViewLayout.sectionInset).padding(.bottom, 10)
            }
        }
    }

    @Environment(\.textScale) private var textScale
    @Environment(\.reportRedaction) private var redaction
    private var redactedPath: String { redaction.masking(booking.categoryPath, .labels) }

    /// The categories used most, or every match of the search; only ones that can be assigned (no groups).
    private var offered: [GiroCrabCore.Category] {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard text.isEmpty else { return Self.matches(text, in: model.categories) }
        var list = NewBookingsSwipe.frequentCategories(model.categories, for: booking.amountCents, excluding: nil, limit: 7)
        if let id = booking.categoryId, !list.contains(where: { $0.id == id }), let own = model.categories.first(where: { $0.id == id }) {
            list = [own] + list.prefix(6)
        }
        return list
    }

    /// Names that begin with the text come first, then names containing it, then ones whose group matches.
    static func matches(_ text: String, in categories: [GiroCrabCore.Category]) -> [GiroCrabCore.Category] {
        let parents = Set(categories.compactMap(\.parentId))
        func rank(_ c: GiroCrabCore.Category) -> Int? {
            if c.name.range(of: text, options: [.anchored, .caseInsensitive, .diacriticInsensitive]) != nil { return 0 }
            if c.name.localizedStandardContains(text) { return 1 }
            return c.path.localizedStandardContains(text) ? 2 : nil
        }
        var found: [(category: GiroCrabCore.Category, rank: Int)] = []
        for c in categories where !parents.contains(c.id) {
            if let r = rank(c) { found.append((c, r)) }
        }
        found.sort { a, b in
            a.rank != b.rank ? a.rank < b.rank : a.category.name.localizedStandardCompare(b.category.name) == .orderedAscending
        }
        return found.map(\.category)
    }

    private func assign(_ c: GiroCrabCore.Category) {
        query = ""
        guard c.id != booking.categoryId else { return }
        // the window stays as it is: after the first click on an open booking the pills must not jump away
        if booking.categoryId == nil { categoryOpen = true }
        model.setCategory(c.id, for: booking)
    }

    // MARK: Tags

    private var tagSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            row("Tags", open: $tagsOpen) {
                if booking.tags.isEmpty {
                    Text("hinzufügen").foregroundStyle(Theme.tertiary)
                } else {
                    Text(verbatim: booking.tags.map(\.name).joined(separator: ", ")).foregroundStyle(Theme.text).sensitive()
                }
            }
            if tagsOpen {
                TagEntryField(carried: Set(booking.tags.map(\.id)), focused: $tagFocused, add: { name in
                    model.addTag(named: name, to: [booking])
                }, owner: booking.id, removeAssigned: { model.removeTag($0, from: [booking.id]) })
                .padding(.horizontal, ViewLayout.sectionInset).padding(.bottom, 10)
            }
        }
    }

    private func claimTagFocus() {
        guard model.pendingTagFocus == booking.id else { return }
        model.pendingTagFocus = nil
        tagsOpen = true
        DispatchQueue.main.async { tagFocused = true }
    }

    // MARK: Recurring, documents, merchant

    private var recurringRow: some View {
        let series = model.recurringSeries(for: booking)
        return Menu {
            RecurringMenuItems(model: model, booking: booking)
        } label: {
            InspectorRowLabel(title: Text("Wiederkehrend"), symbol: "chevron.down") {
                Text(series?.interval.label ?? String(localized: "Nein"))
                    .foregroundStyle(series == nil ? Theme.secondary : Theme.text)
            }
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        .help(series.map { Text("Nächste am \(DateText.medium($0.nextDue))") }
              ?? Text("Markieren Sie die Buchung, damit sie in den anstehenden Fixkosten erscheint."))
    }

    private var documentSection: some View {
        let count = model.documents(for: booking).count
        return VStack(alignment: .leading, spacing: 0) {
            row("Belege", open: $documentsOpen) {
                if count == 0 {
                    Text("hinzufügen").foregroundStyle(dropTargeted ? Theme.accent : Theme.tertiary)
                } else {
                    Text(verbatim: "\(count)").monospacedDigit().foregroundStyle(Theme.text)
                }
            }
            .background(dropTargeted ? Theme.selection : .clear)
            .dropDestination(for: URL.self) { urls, _ in model.attach(urls, to: booking) } isTargeted: { dropTargeted = $0 }
            if documentsOpen { DocumentsCard(booking: booking, showsTitle: false) }
        }
    }

    private var merchantRow: some View {
        let stats = model.merchantStats.flatMap { $0.key == booking.merchant.key ? $0 : nil }
        return Button { model.focusMerchant(of: booking) } label: {
            InspectorRowLabel(title: Text("Bei \(booking.merchant.name) bisher"), titleIsPersonal: true, symbol: "chevron.right") {
                // the place is there before the numbers arrive
                Text(stats.map { "\($0.count) × · \(Money.format($0.totalCents))" } ?? "–")
                    .monospacedDigit().foregroundStyle(Theme.text).fixedSize().sensitive(.amounts)
            }
        }
        .buttonStyle(.plain)
        .disabled(booking.merchant.key.isEmpty)
        .help("Alle Buchungen dieses Händlers im gewählten Zeitraum anzeigen")
    }
}

/// One line: what it is on the left, its value and the arrow on the right.
struct InspectorRowLabel<Value: View>: View {
    let title: Text
    var titleIsPersonal = false
    let symbol: String
    @ViewBuilder let value: () -> Value

    var body: some View {
        HStack(spacing: 8) {
            title.foregroundStyle(Theme.secondary).sensitive(titleIsPersonal ? .personal : [])
            Spacer(minLength: 8)
            value()
            Image(systemName: symbol)
                .font(.system(size: 9, weight: .semibold)).foregroundStyle(Theme.secondary)
                .frame(width: 10)
        }
        .appFont(.callout)
        .lineLimit(1)
        .padding(.horizontal, ViewLayout.sectionInset)
        .frame(maxWidth: .infinity, minHeight: 34)
        .contentShape(Rectangle())
    }
}

private struct InspectorActionLabel: View {
    let title: LocalizedStringKey
    let symbol: String
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
            Text(title).fixedSize()
        }
        .foregroundStyle(isEnabled ? Theme.text : Theme.tertiary)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, minHeight: 28)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.neutralTile))
        .contentShape(Rectangle())
    }
}

/// A category to click on: pale in its own colour, the assigned one stronger and with a tick.
struct CategoryPill: View {
    let category: GiroCrabCore.Category
    let chosen: Bool
    let action: () -> Void

    var body: some View {
        let tint = category.colorHex.isEmpty ? Theme.secondary : Color.readable(hex: category.colorHex)
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        Button(action: action) {
            HStack(spacing: 4) {
                if chosen { Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)) }
                Text(category.name).appFont(.caption, weight: chosen ? .semibold : .regular).lineLimit(1).sensitive(.labels)
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(shape.fill(tint.opacity(chosen ? 0.38 : 0.13)))
            .overlay(shape.strokeBorder(tint.opacity(chosen ? 1 : 0.5)))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}
#endif
