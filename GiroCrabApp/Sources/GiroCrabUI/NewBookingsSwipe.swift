import SwiftUI
import GiroCrabCore

/// iPhone: „Neue Umsätze“ to sort with one thumb (docs/IPHONE_UI.md). Swipe right = the suggestion fits
/// (seen), swipe left = pick a category from the ones used most; afterwards the app asks once whether
/// that payee should always get it (`CategoryRulePrompt`).
enum NewBookingsSwipe {
    /// The categories offered as big buttons: the most used ones of the booking's side (everyday
    /// spending or income, by the category's role), only categories without sub-categories, the
    /// booking's current one left out.
    static func frequentCategories(_ categories: [GiroCrabCore.Category], for amountCents: Int64,
                                   excluding current: Int64?, limit: Int = 5) -> [GiroCrabCore.Category] {
        let parents = Set(categories.compactMap(\.parentId))
        return categories
            .filter { !parents.contains($0.id) && $0.id != current && $0.transactionCount > 0 }
            // an expense gets everyday categories only (no savings plans, transfers, loans), income income ones
            .filter { amountCents < 0 ? $0.effectiveRole == .consumption : $0.effectiveRole == .income }
            .sorted { $0.transactionCount != $1.transactionCount ? $0.transactionCount > $1.transactionCount : $0.name < $1.name }
            .prefix(limit)
            .map { $0 }
    }
}

#if os(iOS)
struct NewBookingsSwipeList: View {
    @Environment(AppModel.self) private var model
    @State private var sorting: SwipeTarget?

    struct SwipeTarget: Identifiable { let booking: Booking; var id: Int64 { booking.id } }

    var body: some View {
        let sections = model.newBookingSections
        List {
            Text("Nach rechts wischen = passt · nach links = Kategorie ändern")
                .appFont(.caption).foregroundStyle(Theme.secondary)
                .listRowSeparator(.hidden)
            if sections.isEmpty {
                ContentUnavailableView("Alles gesehen", systemImage: "checkmark.circle",
                                       description: Text("Keine neuen Umsätze."))
            }
            ForEach(sections) { section in
                Section(section.title) {
                    ForEach(section.bookings, id: \.id) { b in row(b) }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Neue Umsätze")
        .capturableSheet(item: $sorting) { target in
            CategoryButtonsSheet(booking: target.booking) { sorting = nil }
                .presentationDetents([.medium, .large])
        }
    }

    private func row(_ b: Booking) -> some View {
        Button {
            model.selectedBookingID = b.id
            model.showBookingSheet = true
        } label: {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(b.merchantName.isEmpty ? b.counterparty : b.merchantName)
                        .appFont(.body, weight: .semibold).lineLimit(1).sensitive()
                    CategoryFlag(booking: b)
                }
                Spacer()
                Text(Money.format(b.amountCents, currency: b.currency))
                    .appFont(.body, monospacedDigit: true)
                    .foregroundStyle(b.amountCents >= 0 ? Theme.inflow : Theme.outflow)
                    .sensitive(.amounts)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // right: the suggestion fits – the booking is seen and leaves the list
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button { model.setChecked(true, for: b) } label: { Label("Passt", systemImage: "checkmark") }
                .tint(.green)
        }
        // left: choose another category
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button { sorting = SwipeTarget(booking: b) } label: { Label("Kategorie …", systemImage: "tag") }
                .tint(.blue)
        }
    }
}

/// The category choice after a swipe to the left: the most used ones as big buttons, „Alle Kategorien“ for the rest.
private struct CategoryButtonsSheet: View {
    @Environment(AppModel.self) private var model
    let booking: Booking
    let done: () -> Void

    var body: some View {
        let offered = NewBookingsSwipe.frequentCategories(model.categories, for: booking.amountCents, excluding: booking.categoryId)
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(booking.merchantName.isEmpty ? booking.counterparty : booking.merchantName) · \(Money.format(booking.amountCents, currency: booking.currency))")
                        .appFont(.headline).sensitive([.personal, .amounts])
                    if !booking.purpose.isEmpty {
                        Text(booking.purpose).appFont(.caption).foregroundStyle(Theme.secondary).lineLimit(1).sensitive()
                    }
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 8)], alignment: .leading, spacing: 8) {
                    ForEach(offered, id: \.id) { c in
                        Button { pick(c.id) } label: {
                            Label(c.name, systemImage: c.sfSymbol)
                                .appFont(.body)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                                .padding(.horizontal, 12).padding(.vertical, 9)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.systemSurface))
                                .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .sensitive(.labels)
                    }
                    Button {
                        model.selectedBookingID = booking.id
                        done()
                        model.showCategorizer = true
                    } label: {
                        Label("Alle Kategorien", systemImage: "ellipsis")
                            .appFont(.body)
                            .foregroundStyle(Theme.accent)
                            .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                            .padding(.horizontal, 12).padding(.vertical, 9)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.border))
                            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                Text("Oben stehen die Kategorien, die du am häufigsten nimmst.")
                    .appFont(.caption).foregroundStyle(Theme.tertiary)
                Spacer(minLength: 0)
            }
            .padding(16)
            .navigationTitle("Kategorie")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen", action: done) } }
        }
    }

    /// The category, the booking seen; the app then offers „künftig immer so?“ for the payee.
    private func pick(_ id: Int64) {
        model.setCategory(id, for: booking)
        model.setChecked(true, for: booking)
        done()
    }
}
#endif
