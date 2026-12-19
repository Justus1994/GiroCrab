import SwiftUI

/// The tabs at the top of the Auswertung, like the sheets of a workbook (docs/AUSWERTUNG_UI.md).
enum AnalysisTab: Equatable {
    case book, charts, merchants, expenses, income, statement, bank
    case person(String)
    /// A merchant with a tab of its own, by its place: the name stays in the vault.
    case pinned(Int)

    static let key = "analysis.tab"

    var raw: String {
        switch self {
        case .book: "book"
        case .charts: "charts"
        case .merchants: "merchants"
        case .expenses: "expenses"
        case .income: "income"
        case .statement: "statement"
        case .bank: "bank"
        case .person(let key): "person:" + key
        case .pinned(let i): "pinned:\(i)"
        }
    }

    init(raw: String) {
        let fixed: [AnalysisTab] = [.book, .charts, .merchants, .expenses, .income, .statement, .bank]
        if let tab = fixed.first(where: { $0.raw == raw }) { self = tab } else if raw.hasPrefix("person:") { self = .person(String(raw.dropFirst(7))) } else if let i = Int(raw.dropFirst(7)), raw.hasPrefix("pinned:") { self = .pinned(i) } else { self = .book }
    }

    /// Belongs to the Haushaltsbuch (one year, month by month).
    var isBook: Bool {
        switch self {
        case .book, .charts, .merchants, .person, .pinned: true
        default: false
        }
    }

    var title: String {
        switch self {
        case .book, .person: String(localized: "Haushaltsbuch")
        case .charts: String(localized: "Diagramme")
        case .merchants, .pinned: String(localized: "Händler")
        case .expenses: String(localized: "Ausgaben")
        case .income: String(localized: "Einnahmen")
        case .statement: String(localized: "GuV")
        case .bank: String(localized: "Für die Bank")
        }
    }
}

struct AnalysisTabBar: View {
    let tab: AnalysisTab
    let persons: [MonthMatrix.Person]
    let pinned: [String]
    let open: (AnalysisTab) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .bottom, spacing: 0) { left; Spacer(minLength: 24); right }
            ScrollView(.horizontal, showsIndicators: false) { HStack(alignment: .bottom, spacing: 0) { left; right } }
        }
        .padding(.horizontal, 24).padding(.top, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .bottom) { Rectangle().fill(Theme.border).frame(height: 1) }
        .background(Theme.secondary.opacity(0.05))
    }

    @ViewBuilder private var left: some View {
        item(.book)
        if persons.count > 1 {
            ForEach(persons.filter { !$0.name.isEmpty }, id: \.key) { item(.person($0.key), $0.name) }
        }
        item(.charts)
        item(.merchants)
        ForEach(Array(pinned.enumerated()), id: \.offset) { item(.pinned($0.offset), $0.element) }
    }

    @ViewBuilder private var right: some View {
        item(.expenses)
        item(.income)
        item(.statement)
        item(.bank)
    }

    private func item(_ target: AnalysisTab, _ name: String? = nil) -> some View {
        let isOpen = target == tab
        let shape = UnevenRoundedRectangle(topLeadingRadius: 7, topTrailingRadius: 7, style: .continuous)
        return Button { open(target) } label: {
            Text(name ?? target.title).lineLimit(1).fixedSize().sensitive(name == nil ? [] : .personal)
                .appFont(.body, weight: isOpen ? .semibold : .regular)
                .foregroundStyle(isOpen ? Theme.text : Theme.secondary)
                .padding(.horizontal, 15).padding(.vertical, 7)
                .background {
                    if isOpen {
                        // covers the line below, so the sheet and its tab are one
                        shape.fill(Theme.canvas)
                            .overlay(shape.stroke(Theme.border, lineWidth: 1))
                            .overlay(alignment: .top) { Theme.accent.frame(height: 2.5) }
                            .clipShape(shape)
                            .overlay(alignment: .bottom) { Theme.canvas.frame(height: 1).padding(.horizontal, 1) }
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOpen ? .isSelected : [])
    }
}
