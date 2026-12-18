import SwiftUI
import GiroCrabCore

extension AppModel {
    static let allAccountsCollapsedKey = "sidebar.allAccountsCollapsed"

    /// Groups and accounts under „Alle Konten“ are listed: the root is open,
    /// or the sidebar search runs (collapse is ignored so matches stay reachable).
    var showsAccountTree: Bool { !allAccountsCollapsed || isSidebarAccountSearching }
}

/// The total balance of „Alle Konten“, one amount per currency.
enum AllAccountsTotal {
    /// Accounts counted in the total (`inTotal`: not archived, not in a group
    /// left out of the total), summed per currency: other currencies first
    /// (alphabetical), euro last, like MoneyMoney.
    static func totals(of accounts: [Account]) -> [(currency: String, cents: Int64)] {
        var sums: [String: Int64] = [:]
        for a in accounts where a.inTotal {
            let code = a.currency.isEmpty ? "EUR" : a.currency.uppercased()
            sums[code, default: 0] += a.balanceCents
        }
        return sums
            .map { (currency: $0.key, cents: $0.value) }
            .sorted { ($0.currency == "EUR" ? 1 : 0, $0.currency) < ($1.currency == "EUR" ? 1 : 0, $1.currency) }
    }
}

/// Header total of the stream: one primary amount in the base currency, the
/// other currencies listed separately (#569) – never mixed into one number.
enum HeaderTotal {
    struct Split: Equatable {
        var currency: String
        var cents: Int64
        var others: [Other]
        struct Other: Equatable { var currency: String; var cents: Int64 }
    }

    /// Primary = EUR, or the single shared currency when no EUR account is
    /// there; others = every further currency (alphabetical).
    static func split(_ items: [(currency: String, cents: Int64)]) -> Split {
        var sums: [String: Int64] = [:]
        for i in items { sums[i.currency.isEmpty ? "EUR" : i.currency.uppercased(), default: 0] += i.cents }
        let primary = sums["EUR"] != nil || sums.count != 1 ? "EUR" : sums.keys.first!
        return Split(
            currency: primary,
            cents: sums[primary] ?? 0,
            others: sums.filter { $0.key != primary }.sorted { $0.key < $1.key }.map { .init(currency: $0.key, cents: $0.value) }
        )
    }
}

/// Heading „Konten“ and root row of the account tree: opens the overview of all accounts, folds
/// every group away and shows the total per currency.
struct AllAccountsRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.sidebarUsesLargeText) private var usesLargeText
    private var selected: Bool { model.sidebarRowSelection(for: .allAccounts).isSelected }

    var body: some View {
        let hasAccounts = !model.allAccounts.isEmpty
        let open = model.showsAccountTree
        let toggle = {
            let recursive = SidebarInput.isOptionPressed
            withAnimation(Motion.animation(.easeInOut(duration: 0.15))) {
                model.toggleAllAccountsCollapsed(recursive: recursive)
            }
        }
        HStack(alignment: .sidebarTreeTitle, spacing: DisclosureChevron.gap) {
            if hasAccounts {
                Button(action: toggle) {
                    DisclosureChevron(open: open)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityLabel(open ? "Konten einklappen" : "Konten ausklappen")
                .accessibilityValue(open ? "Ausgeklappt" : "Eingeklappt")
            } else {
                Color.clear.frame(width: DisclosureChevron.width, height: 18) // keeps the icon axis
            }
            #if os(macOS)
            let totals = AllAccountsTotal.totals(of: model.allAccounts)
            SidebarValueRow(hasAmount: !totals.isEmpty) {
                HStack(spacing: DisclosureChevron.gap) {
                    Text("Konten").lineLimit(1).sidebarHeading()
                    AccountsHeadingMenu()
                }
            } amount: {
                VStack(alignment: .trailing, spacing: 1) {
                    ForEach(totals, id: \.currency) { total in
                        totalAmount(total)
                    }
                }
            }
            #else
            let layout = usesLargeText
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                : AnyLayout(HStackLayout(spacing: DisclosureChevron.gap))
            layout {
                HStack(spacing: DisclosureChevron.gap) {
                    Text("Konten")
                        .lineLimit(usesLargeText ? nil : 1)
                        .fixedSize(horizontal: false, vertical: usesLargeText)
                        .sidebarHeading()
                    AccountsHeadingMenu()
                }
                if !usesLargeText {
                    Spacer(minLength: 2)
                }
                ForEach(AllAccountsTotal.totals(of: model.allAccounts), id: \.currency) { total in
                    totalAmount(total)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            #endif
        }
    }

    private func totalAmount(_ total: (currency: String, cents: Int64)) -> some View {
        Text(Money.format(total.cents, currency: total.currency))
            .sensitive(.amounts)
            .appFont(.callout, weight: .semibold, monospacedDigit: true)
            .foregroundStyle(selected || !SidebarSum.isShort(total.cents, currency: total.currency, accounts: model.allAccounts) ? AnyShapeStyle(.primary) : AnyShapeStyle(Theme.negative))
            .lineLimit(1)
            .fixedSize()
    }
}
