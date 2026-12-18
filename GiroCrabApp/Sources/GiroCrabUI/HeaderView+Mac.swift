#if os(macOS)
import SwiftUI
import GiroCrabCore

/// The one button of the header chart: names the view and opens everything about it. Design page: `docs/DARSTELLUNG_UI.md`.
struct HeaderViewButton: View {
    @Binding var collapsed: Bool
    /// Only a balance line has a forecast.
    let offersForecast: Bool
    @AppStorage(BalanceChartStyle.defaultsKey) private var style: BalanceChartStyle = .line
    @AppStorage(ForecastData.headerKey) private var showForecast = true
    @AppStorage(ForecastData.horizonKey) private var days = ForecastData.horizon
    @AppStorage(ViewLayout.budgetsKey) private var showBudgets = true
    @AppStorage(StreamCard.hiddenKey) private var hiddenCards = ""
    @Environment(\.openWindow) private var openWindow
    @State private var isOpen = false

    private var title: String { collapsed ? String(localized: "Aus") : style.title }

    var body: some View {
        Button { isOpen.toggle() } label: {
            HStack(spacing: 6) {
                Image(systemName: collapsed ? "eye.slash" : style.systemImage)
                ZStack(alignment: .leading) {
                    // the widest name keeps the place
                    ForEach(BalanceChartStyle.allCases) { Text($0.title).hidden() }
                    Text(title)
                }
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold)).foregroundStyle(Theme.secondary)
            }
            .appFont(.callout)
            .foregroundStyle(Theme.text)
            .fixedSize()
            .padding(.horizontal, 9).padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.neutralTile))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Diagramm")
        .accessibilityValue(title)
        .capturablePopover(isPresented: $isOpen, arrowEdge: .bottom) { window }
    }

    private var window: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 2) {
                ForEach(BalanceChartStyle.allCases) { s in
                    choice(s.title, s.systemImage, chosen: !collapsed && style == s) { style = s; collapsed = false }
                }
                choice(String(localized: "Aus"), "eye.slash", chosen: collapsed) { collapsed = true }
            }
            .padding(3)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.neutralTile.opacity(0.6)))
            Divider()
            HStack {
                Text("Vorschau")
                Spacer()
                Picker("Vorschau", selection: Binding(get: { showForecast ? days : 0 }, set: { value in
                    showForecast = value > 0
                    if value > 0 { days = value }
                })) {
                    Text("Aus").tag(0)
                    ForEach(ForecastData.horizons, id: \.self) { Text("\($0) Tage").tag($0) }
                }
                .labelsHidden().fixedSize()
            }
            .disabled(!offersForecast || collapsed || style != .line)
            .help("Wie sich der Stand mit den erwarteten Zahlungen entwickelt. Der Punkt zeigt den tiefsten Stand.")
            Toggle(isOn: Binding(
                get: { showBudgets && !StreamCard.hidden(hiddenCards).contains(.budgets) },
                set: { showBudgets = $0; if $0 { hiddenCards = StreamCard.setHidden(.budgets, false, in: hiddenCards) } }
            )) { Text("Budgets anzeigen").frame(maxWidth: .infinity, alignment: .leading) }
                .toggleStyle(.switch).controlSize(.mini)
            Toggle(isOn: Binding(get: { !StreamCard.hidden(hiddenCards).contains(.cashflow) },
                                 set: { hiddenCards = StreamCard.setHidden(.cashflow, !$0, in: hiddenCards) })) {
                Text("Cashflow anzeigen").frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch).controlSize(.mini)
            Divider()
            Button("Kontoangaben wählen …") { isOpen = false; openWindow(id: BookingHeaderCustomizeWindow.id) }
                .buttonStyle(.plain).foregroundStyle(Theme.secondary)
        }
        .appFont(.body)
        .padding(12)
        .frame(width: 290)
    }

    private func choice(_ title: String, _ symbol: String, chosen: Bool, action: @escaping () -> Void) -> some View {
        Button { withAnimation(Motion.animation(.easeInOut(duration: 0.25)), action) } label: {
            VStack(spacing: 3) {
                Image(systemName: symbol)
                Text(title).appFont(.caption)
            }
            .foregroundStyle(chosen ? Theme.text : Theme.secondary)
            .frame(maxWidth: .infinity, minHeight: 42)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(chosen ? Theme.selection : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// A slider between named positions, always visible in the filter row: grey in its neutral position, in the
/// signal colour as soon as it narrows the list. The texts can be clicked, too.
struct FilterSlider: View {
    let left: Text
    let right: Text
    /// Three positions: the middle is neutral; two: the left one.
    var hasMiddle = false
    /// -1 left, 0 middle, 1 right.
    @Binding var position: Int
    private var neutral: Int { hasMiddle ? 0 : -1 }

    var body: some View {
        let isSet = position != neutral
        HStack(spacing: 8) {
            name(left, at: -1)
            Capsule()
                .fill(isSet ? Theme.signal : Theme.tertiary.opacity(0.55))
                .frame(width: hasMiddle ? 42 : 30, height: 18)
                .overlay(alignment: position < 0 ? .leading : position > 0 ? .trailing : .center) {
                    Circle().fill(.white).shadow(color: .black.opacity(0.25), radius: 1, y: 0.5).padding(2)
                }
                .contentShape(Capsule())
                .gesture(DragGesture(minimumDistance: 0).onEnded { value in
                    let width: CGFloat = hasMiddle ? 42 : 30
                    if abs(value.translation.width) < 3, !hasMiddle { set(-position); return }
                    let share = value.location.x / width
                    set(!hasMiddle ? (share < 0.5 ? -1 : 1) : share < 0.34 ? -1 : share > 0.66 ? 1 : 0)
                })
            name(right, at: 1)
        }
        .appFont(.callout)
        .fixedSize()
        .accessibilityElement(children: .contain)
    }

    private func name(_ text: Text, at place: Int) -> some View {
        let chosen = position == place
        return Button { set(hasMiddle && chosen ? 0 : place) } label: {
            // the bold width is always reserved: nothing moves
            ZStack {
                text.fontWeight(.semibold).hidden()
                text.fontWeight(chosen ? .semibold : .regular)
                    .foregroundStyle(chosen ? (position != neutral ? Theme.signal : Theme.text) : Theme.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private func set(_ value: Int) {
        withAnimation(Motion.animation(.easeInOut(duration: 0.15))) { position = value }
    }
}

extension AppModel {
    /// Sum of the bookings the bank has announced but not booked yet, for the accounts the header's balance counts
    /// (its currency only); 0 = none. Off the main thread, a few weeks of bookings.
    func pendingSum(accounts: [Int64]) async -> Int64 {
        guard !accounts.isEmpty else { return 0 }
        let from = DateText.iso(Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date())
        let currencies = Dictionary(allAccounts.map { ($0.id, $0.currency) }, uniquingKeysWith: { a, _ in a })
        let currency = balanceCurrency
        let rows = try? await vaultOffMain { vault in
            try vault.listTransactions(filter: BookingFilter(
                accountIds: accounts, categoryId: nil, includeSubcategories: true, uncategorizedOnly: false,
                search: nil, dateFrom: from, dateTo: nil, limit: 5_000, offset: 0, scope: .all,
                merchantKey: nil, direction: .all, checked: nil, wholeDays: true,
                amountMinCents: nil, amountMaxCents: nil)).transactions
                .filter { $0.isPending && currencies[$0.accountId] == currency }
                .reduce(Int64(0)) { $0 + $1.amountCents }
        }
        return (rows ?? nil) ?? 0
    }

    /// The accounts whose balance the header shows; empty where there is none (categories, loans …).
    var headerBalanceAccounts: [Int64] {
        switch shownSelection {
        case .allAccounts, .none: liquidAccounts.map(\.id)
        case .account(let id): account(for: id).map { $0.kind == .loan || $0.kind == .order ? [] : [$0.id] } ?? []
        case .group, .bank, .userGroup: accountIDs(for: shownSelection)
        default: []
        }
    }
}
#endif
