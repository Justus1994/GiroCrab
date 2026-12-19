import SwiftUI
import GiroCrabCore

/// „Händler“ (docs/AUSWERTUNG_UI.md): everything paid to one merchant in the year, month by month.
struct MerchantsView: View {
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif
    let merchants: [MerchantSum]
    let data: MonthData
    let picked: String?
    let pick: (String?) -> Void
    let pin: (String) -> Void
    @State private var search = ""

    private var isNarrow: Bool {
        #if os(iOS)
        sizeClass == .compact
        #else
        false
        #endif
    }

    var body: some View {
        let chosen = merchants.first { $0.key == picked }
        if merchants.isEmpty {
            Text("Keine Buchungen in diesem Zeitraum.").appFont(.callout).foregroundStyle(Theme.secondary)
            Spacer()
        } else if isNarrow {
            if let chosen {
                Button("Alle Händler", systemImage: "chevron.left") { pick(nil) }.buttonStyle(.plain).foregroundStyle(Theme.accent)
                detail(chosen)
            } else { list(nil) }
        } else {
            HStack(alignment: .top, spacing: 28) {
                list(chosen ?? merchants.first).frame(width: 270)
                // pinned, but nothing paid there this year
                if picked != nil, chosen == nil {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Keine Buchungen in diesem Zeitraum.").foregroundStyle(Theme.secondary)
                        if let picked, data.pinnedMerchants.contains(picked) { Button("Reiter entfernen") { pin(picked) } }
                    }
                    .appFont(.callout).frame(maxWidth: .infinity, alignment: .leading)
                } else if let m = chosen ?? merchants.first { detail(m) }
            }
        }
    }

    private func list(_ selected: MerchantSum?) -> some View {
        let shown = search.isEmpty ? merchants : merchants.filter { $0.name.localizedCaseInsensitiveContains(search) || $0.category.localizedCaseInsensitiveContains(search) }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.secondary)
                TextField("Händler suchen", text: $search).textFieldStyle(.plain)
                if !search.isEmpty {
                    Button("Suche löschen", systemImage: "xmark.circle.fill") { search = "" }
                        .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(Theme.tertiary)
                }
            }
            .appFont(.callout).padding(.horizontal, 10).padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.border, lineWidth: 1))
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(shown) { m in
                        let on = m.key == selected?.key
                        Button { pick(m.key) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(m.name).fontWeight(on ? .semibold : .regular).lineLimit(1).sensitive(.personal)
                                    Text(m.category).appFont(.caption).foregroundStyle(Theme.secondary).lineLimit(1).sensitive(.labels)
                                }
                                Spacer(minLength: 8)
                                Text(verbatim: MonthMatrixView.euro(m.total) + " €").monospacedDigit().fixedSize().sensitive(.amounts)
                            }
                            .appFont(.callout).padding(.horizontal, 12).padding(.vertical, 6)
                            .background(on ? Theme.accent.opacity(0.14) : .clear)
                            .overlay(alignment: .leading) { if on { Theme.accent.frame(width: 3) } }
                            .clipShape(RoundedRectangle(cornerRadius: 6)).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                    }
                    if shown.isEmpty { Text("Kein Händler gefunden.").appFont(.callout).foregroundStyle(Theme.secondary).padding(.top, 12) }
                }
                .padding(.bottom, 24)
            }
        }
    }

    private func detail(_ m: MerchantSum) -> some View {
        let isPinned = data.pinnedMerchants.contains(m.key)
        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text(m.name).appFont(.title3, weight: .semibold).lineLimit(1).sensitive(.personal)
                    Spacer()
                    Button(isPinned ? "Reiter entfernen" : "Als Reiter anheften") { pin(m.key) }
                }
                MerchantFacts(merchant: m, data: data)
                MerchantBars(months: m.months).frame(height: 190)
                MerchantList(merchant: m, data: data)
            }
            .padding(.bottom, 24).padding(.trailing, 12)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct MerchantFacts: View {
    let merchant: MerchantSum
    let data: MonthData

    var body: some View {
        let top = merchant.months.indices.max { merchant.months[$0] < merchant.months[$1] } ?? 0
        let paid = data.persons.map { p in (p.name, merchant.entries.filter { $0.person == p }.reduce(Int64(0)) { $0 + $1.shown }) }.filter { $0.1 > 0 }
        HStack(alignment: .top, spacing: 36) {
            fact(Text("Im Jahr"), MonthMatrixView.euro(merchant.total) + " €")
            fact(Text("Ø pro Monat"), MonthMatrixView.euro(merchant.total / Int64(data.elapsed)) + " €")
            fact(Text("Teuerster Monat"), "\(MonthMatrixView.monthNames[top]) · \(MonthMatrixView.euro(merchant.months[top])) €")
            if paid.count > 1, merchant.total > 0 {
                fact(Text(verbatim: paid.map(\.0).joined(separator: " · ")), paid.map { BookShare.percent($0.1, of: paid.reduce(0) { $0 + $1.1 }) }.joined(separator: " · "), personal: true)
            }
        }
    }

    private func fact(_ title: Text, _ value: String, personal: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            title.appFont(.callout).foregroundStyle(Theme.secondary).lineLimit(1).sensitive(personal ? .personal : [])
            Text(verbatim: value).appFont(.title3, weight: .semibold, monospacedDigit: true).lineLimit(1).sensitive(.amounts)
        }
    }
}

private struct MerchantBars: View {
    let months: [Int64]

    var body: some View {
        let top = CGFloat(max(1, months.max() ?? 1))
        GeometryReader { geo in
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(months.indices, id: \.self) { m in
                    VStack(spacing: 4) {
                        Text(verbatim: months[m] > 0 ? MonthMatrixView.euro(months[m]) : " ").appFont(.caption, monospacedDigit: true)
                        UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4).fill(Theme.accent)
                            .frame(height: max(0, (geo.size.height - 48) * CGFloat(max(0, months[m])) / top))
                        Theme.border.frame(height: 1).padding(.horizontal, -5).padding(.top, -4)
                        Text(verbatim: MonthMatrixView.monthNames[m]).appFont(.caption).lineLimit(1)
                    }
                    .foregroundStyle(Theme.secondary).frame(maxWidth: .infinity)
                }
            }
        }
        .sensitive(.amounts).accessibilityElement(children: .combine)
    }
}

private struct MerchantList: View {
    let merchant: MerchantSum
    let data: MonthData
    var limit = Int.max

    private struct Item: Identifiable { let id: Int; let date: String; let text: String; let person: String; let cents: Int64 }

    /// The orders of the customer account say more than its payments.
    private var showsOrders: Bool { data.ordersFromAccount && merchant.key.hasPrefix("amazon") }
    private var items: [Item] {
        showsOrders ? data.orders.reversed().enumerated().map { .init(id: $0.offset, date: $0.element.date, text: $0.element.text, person: $0.element.person, cents: $0.element.cents) }
            : merchant.entries.enumerated().map { .init(id: $0.offset, date: $0.element.date, text: $0.element.item, person: $0.element.person.name, cents: $0.element.shown) }
    }

    var body: some View {
        let items = items, severalPersons = data.persons.count > 1
        VStack(alignment: .leading, spacing: 0) {
            Text(showsOrders ? "Bestellungen" : "Buchungen").appFont(.body, weight: .semibold).padding(.bottom, 6)
            ForEach(items.prefix(limit)) { i in
                HStack(spacing: 12) {
                    Text(verbatim: MonthMatrixView.day(i.date)).foregroundStyle(Theme.secondary).frame(width: 52, alignment: .leading)
                    Text(i.text).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).sensitive(showsOrders ? .personal : .labels)
                    if severalPersons { Text(i.person).foregroundStyle(Theme.secondary).lineLimit(1).frame(width: 100, alignment: .leading).sensitive(.personal) }
                    Text(Money.format(i.cents)).frame(width: 90, alignment: .trailing).sensitive(.amounts)
                }
                .appFont(.callout, monospacedDigit: true).padding(.vertical, 6)
                Divider()
            }
            if items.count > limit { Text("\(items.count - limit) weitere").appFont(.caption).foregroundStyle(Theme.secondary).padding(.top, 6) }
        }
    }
}

/// One merchant on an A4 page.
struct MerchantPrintPage: View {
    let merchant: MerchantSum
    let data: MonthData

    static let size = CGSize(width: 595, height: 842)

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(verbatim: merchant.name + " " + String(data.year)).font(.system(size: 20, weight: .bold))
            MerchantFacts(merchant: merchant, data: data)
            MerchantBars(months: merchant.months).frame(height: 160)
            MerchantList(merchant: merchant, data: data, limit: 17)
            Spacer(minLength: 0)
        }
        .foregroundStyle(.black).padding(40)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading).background(.white)
    }
}
