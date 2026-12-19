import SwiftUI
import Charts
import GiroCrabCore

/// One colour per category and person, the same in the table, all diagrams and the Excel file:
/// fixed costs strong, flexible costs light.
struct BookPalette: Equatable {
    /// Strong and light of one hue.
    struct Hue: Equatable { let strong: String; let light: String }

    static let hues: [Hue] = [
        .init(strong: "#3F7FC4", light: "#9CC0E6"), .init(strong: "#DE8A30", light: "#EFB56F"), .init(strong: "#8A63C9", light: "#BFA6E6"),
        .init(strong: "#2FA39A", light: "#8ED1CA"), .init(strong: "#D2554F", light: "#EDA5A1"), .init(strong: "#4E9E63", light: "#7CC08F"),
        .init(strong: "#C25F8E", light: "#DF93B4"), .init(strong: "#BD9C2C", light: "#DFC862"), .init(strong: "#8C6D5A", light: "#C2A898"),
        .init(strong: "#5F7387", light: "#A9B8C6"), .init(strong: "#7F8F3C", light: "#BCC884"),
    ]
    /// Terracotta and honey first; the light one is for flexible costs.
    static let persons: [Hue] = [
        .init(strong: "#CF7A5B", light: "#EBB7A2"), .init(strong: "#DDB05F", light: "#EFD9A6"), .init(strong: "#7FA58A", light: "#BFD6C6"),
        .init(strong: "#7A93B0", light: "#BDCCDC"), .init(strong: "#A57F9C", light: "#D5C0CF"),
    ]
    private static let incomes: [[String]] = [
        ["#6FA87A", "#A9D0B0", "#4F8A66", "#CBE3CF"], ["#D9A441", "#EBCB86", "#C97F4E", "#E3B8A0"],
        ["#5E9CA0", "#9DC7C9", "#447F86", "#C5DEDF"], ["#8A8FC4", "#B9BCE0", "#6A6FA8", "#D6D8EE"],
    ]
    private static let grey = Hue(strong: "#8E9196", light: "#C3C5C9")

    private var groups: [String: Int] = [:]
    private var order: [String: Int] = [:]

    /// - Parameter data: all accounts, so a colour stays whatever counts.
    init(_ data: MonthData) {
        let matrix = data.matrix()
        // fixed costs take the first hues, flexible ones go on behind them: neighbours stay apart
        var next = 0, flexible = 5
        for section in [MonthMatrix.Section.fixed, .flexible, .savings] {
            for row in matrix[section]?.children ?? [] {
                let key = Self.key(row)
                guard groups[key] == nil else { continue }
                var i = section == .fixed ? next : flexible
                for _ in Self.hues where groups.values.contains(i) { i = (i + 1) % Self.hues.count }
                groups[key] = i
                if section == .fixed { next = (i + 1) % Self.hues.count } else { flexible = (i + 1) % Self.hues.count }
            }
        }
        for (i, p) in data.persons.enumerated() { order[p.key] = i }
    }

    static func key(_ row: MonthMatrix.Row) -> String { row.id.split(separator: "/", omittingEmptySubsequences: false).dropFirst().first.map(String.init) ?? "" }

    func hex(group: String, strong: Bool) -> String {
        let hue = groups[group].map { Self.hues[$0] } ?? Self.grey
        return strong ? hue.strong : hue.light
    }
    func hex(person: String, strong: Bool = true) -> String {
        let hue = order[person].map { Self.persons[$0 % Self.persons.count] } ?? Self.grey
        return strong ? hue.strong : hue.light
    }
    func hex(income person: String, place: Int) -> String {
        let list = Self.incomes[(order[person] ?? 0) % Self.incomes.count]
        return list[place % list.count]
    }
    /// The colour in front of a row of the table.
    func hex(_ row: MonthMatrix.Row) -> String {
        switch row.section {
        case .income:
            row.isPerson ? hex(person: Self.key(row)) : hex(income: Self.key(row), place: max(0, MonthClassifier.incomeRank(row.name)) % 4)
        case .fixed: hex(group: Self.key(row), strong: true)
        case .flexible, .savings: hex(group: Self.key(row), strong: false)
        }
    }
    func color(_ row: MonthMatrix.Row) -> Color { Color(hex: hex(row)) }
}

/// The diagrams of „Diagramme“, each a tile.
enum ChartKind: String, BoardKind {
    case income, costs, persons, fixed, flexible, months, fixedBars, flexibleBars, left, shares
    var id: String { rawValue }

    static let layoutKey = "analysis.charts.layout"
    static let standard: [BoardTile<ChartKind>] = [
        .init(.income, .tall), .init(.costs, .tall), .init(.persons, .tall), .init(.fixed), .init(.flexible), .init(.months),
        .init(.shares), .init(.left, .tall), .init(.fixedBars), .init(.flexibleBars),
    ]

    var title: String {
        switch self {
        case .income: String(localized: "Woher kommt das Geld?")
        case .costs: String(localized: "Alle Kosten")
        case .persons: String(localized: "Fix und flexibel, je Person")
        case .fixed: String(localized: "Nur Fixkosten")
        case .flexible: String(localized: "Nur flexible Kosten")
        case .months: String(localized: "Kosten je Monat")
        case .fixedBars: String(localized: "Fixkosten nach Kategorie")
        case .flexibleBars: String(localized: "Flexible Kosten nach Kategorie")
        case .shares: String(localized: "Wer trägt wie viel?")
        case .left: String(localized: "Einnahmen, Kosten, Übrig")
        }
    }

    var sizes: [HomeTileSize] {
        switch self {
        case .costs: [.tall, .large]
        case .shares: [.large, .full]
        case .income, .persons: [.tall, .medium, .wide, .large]
        default: [.medium, .tall, .wide, .large]
        }
    }
}

/// Everything the diagrams show, calculated once.
struct BookFigures {
    struct Slice: Identifiable { let id: String; let name: String; let cents: Int64; let hex: String }
    struct Share: Identifiable { let id: String; let name: String; let parts: [Int64]; var bold = false }

    /// The Excel file has no accent colour of the app.
    static let monthColors = (income: "4E9E63", costs: "E0A25A", left: "5B8FD0", fixed: "5F7387", flexible: "A9B8C6")

    let data: MonthData
    let matrix: MonthMatrix
    let palette: BookPalette
    let income: [Slice]
    let fixed: [Slice]
    let flexible: [Slice]
    let persons: [PersonShare]
    let shares: [Share]

    init(_ data: MonthData, palette: BookPalette) {
        self.data = data
        self.palette = palette
        let matrix = data.matrix()
        self.matrix = matrix
        func slices(_ s: MonthMatrix.Section) -> [Slice] {
            (matrix[s]?.children ?? []).filter { $0.total > 0 }.map { .init(id: $0.id, name: $0.name, cents: $0.total, hex: palette.hex($0)) }
        }
        fixed = slices(.fixed)
        flexible = slices(.flexible)
        let several = data.persons.count > 1
        income = data.persons.flatMap { p -> [Slice] in
            Dictionary(grouping: data.entries.filter { $0.section == .income && $0.person == p }, by: \.itemKey)
                .map { (name: $0.value[0].item, cents: $0.value.reduce(Int64(0)) { $0 + $1.shown }) }
                .filter { $0.cents > 0 }.sorted { ($1.cents, $0.name) < ($0.cents, $1.name) }.enumerated().map { i, part in
                    Slice(id: p.key + "/" + part.name, name: several && !p.name.isEmpty ? "\(part.name) · \(p.name)" : part.name, cents: part.cents,
                          hex: palette.hex(income: p.key, place: i))
                }
        }
        let persons = data.shares(data.shared)
        self.persons = persons
        var rows = [Share(id: "income", name: String(localized: "Einkommen"), parts: persons.map(\.income), bold: true),
                    Share(id: "costs", name: String(localized: "Alle Kosten"), parts: persons.map(\.costs), bold: true)]
        var seen = Set<String>()
        for row in (matrix[.fixed]?.children ?? []) + (matrix[.flexible]?.children ?? []) where seen.insert(BookPalette.key(row)).inserted {
            let key = BookPalette.key(row)
            rows.append(.init(id: key, name: row.name, parts: persons.map { $0.groups[key] ?? 0 }))
        }
        shares = rows.filter { $0.parts.contains { $0 > 0 } }
    }
}

/// Part of a ring whose gaps are as wide inside as outside.
private struct RingPiece: Shape {
    let from: Double
    let to: Double
    let gapBefore: CGFloat
    let gapAfter: CGFloat

    func path(in rect: CGRect) -> Path {
        let outer = min(rect.width, rect.height) / 2, inner = outer * 0.6
        let center = CGPoint(x: rect.midX, y: rect.midY)
        func angles(_ r: CGFloat) -> (Angle, Angle) {
            let full = (to - from) * 2 * .pi
            var a = Double(gapBefore / 2 / r), b = Double(gapAfter / 2 / r)
            // a very small part stays visible
            if a + b > full * 0.7 { let f = full * 0.7 / (a + b); a *= f; b *= f }
            return (.radians(from * 2 * .pi - .pi / 2 + a), .radians(to * 2 * .pi - .pi / 2 - b))
        }
        let o = angles(outer), i = angles(inner)
        var p = Path()
        p.addArc(center: center, radius: outer, startAngle: o.0, endAngle: o.1, clockwise: false)
        p.addArc(center: center, radius: inner, startAngle: i.1, endAngle: i.0, clockwise: true)
        p.closeSubpath()
        return p
    }
}

/// A ring and its list. Several groups are kept apart by a wide gap.
private struct BookRing: View {
    struct Group { var title: String?; let slices: [BookFigures.Slice]; var total: Int64 { slices.reduce(0) { $0 + $1.cents } } }
    let caption: LocalizedStringKey
    let groups: [Group]
    /// Lines that fit into the list.
    let lines: Int
    /// The shares of a group add up to 100 %, not those of the ring.
    var sharesInGroup = false
    var personal = false

    private struct Piece: Identifiable { let id: String; let hex: String; let from: Double; let to: Double; let before: CGFloat; let after: CGFloat }

    private var total: Int64 { groups.reduce(0) { $0 + $1.total } }

    private var pieces: [Piece] {
        let shown = groups.filter { $0.total > 0 }, all = Double(max(1, total))
        var sum: Int64 = 0, out: [Piece] = []
        for g in shown {
            for (i, s) in g.slices.enumerated() {
                let edge: CGFloat = shown.count > 1 ? 6 : 1.2, one = shown.count == 1 && g.slices.count == 1
                out.append(.init(id: s.id, hex: s.hex, from: Double(sum) / all, to: Double(sum + s.cents) / all,
                                 before: one ? 0 : i == 0 ? edge : 1.2, after: one ? 0 : i == g.slices.count - 1 ? edge : 1.2))
                sum += s.cents
            }
        }
        return out
    }

    /// The small ones at the end become one line when there is no room.
    private func fitted(_ slices: [BookFigures.Slice], _ room: Int) -> [BookFigures.Slice] {
        guard slices.count > max(2, room) else { return slices }
        let kept = Set(slices.sorted { $0.cents > $1.cents }.prefix(max(1, room - 1)).map(\.id))
        let rest = slices.filter { !kept.contains($0.id) }
        return slices.filter { kept.contains($0.id) }
            + [.init(id: "rest" + (slices.first?.id ?? ""), name: String(localized: "\(rest.count) weitere"), cents: rest.reduce(0) { $0 + $1.cents }, hex: "#8E9196")]
    }

    var body: some View {
        let shown = groups.filter { $0.total > 0 }
        let free = lines - shown.filter { $0.title != nil }.count
        let count = max(1, shown.reduce(0) { $0 + $1.slices.count })
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                ForEach(pieces) { p in
                    RingPiece(from: p.from, to: p.to, gapBefore: p.before, gapAfter: p.after).fill(Color(hex: p.hex))
                }
                VStack(spacing: 0) {
                    Text(verbatim: MonthMatrixView.euro(total) + " €").appFont(.callout, weight: .semibold, monospacedDigit: true).sensitive(.amounts)
                    Text(caption).appFont(.caption2).foregroundStyle(Theme.secondary)
                }
                .lineLimit(1).minimumScaleFactor(0.6).frame(width: 50)
            }
            .frame(width: 100, height: 100).sensitive(.amounts)
            .accessibilityElement(children: .combine)
            VStack(alignment: .leading, spacing: 3) {
                ForEach(Array(shown.enumerated()), id: \.offset) { i, g in
                    if let title = g.title {
                        row(Text(title).fontWeight(.semibold), nil, g.total, sharesInGroup ? nil : total, bold: true).padding(.top, i > 0 ? 5 : 0)
                    }
                    ForEach(fitted(g.slices, shown.count == 1 ? free : max(2, free * g.slices.count / count))) { s in
                        row(Text(s.name), s.hex, s.cents, sharesInGroup ? g.total : total)
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: 460, maxHeight: .infinity, alignment: .center)
    }

    private func row(_ name: Text, _ hex: String?, _ cents: Int64, _ total: Int64?, bold: Bool = false) -> some View {
        HStack(spacing: 6) {
            if let hex { RoundedRectangle(cornerRadius: 3).fill(Color(hex: hex)).frame(width: 9, height: 9) }
            name.lineLimit(1).truncationMode(personal ? .middle : .tail).sensitive(hex == nil ? [] : personal ? .personal : .labels)
            Spacer(minLength: 4)
            Text(verbatim: MonthMatrixView.euro(cents) + " €").fontWeight(bold ? .semibold : .regular).fixedSize().sensitive(.amounts)
            Text(verbatim: total.map { BookShare.percent(cents, of: $0) } ?? "").foregroundStyle(Theme.secondary)
                .frame(width: 34, alignment: .trailing).sensitive(.amounts)
        }
        .appFont(.subheadline, monospacedDigit: true)
    }
}

enum BookShare {
    static func percent(_ cents: Int64, of total: Int64) -> String {
        (total > 0 ? Double(cents) / Double(total) : 0).formatted(.percent.precision(.fractionLength(0)))
    }
}

/// The content of one diagram tile.
struct ChartTile: View {
    @Environment(\.textScale) private var scale
    let kind: ChartKind
    let rows: Int
    let figures: BookFigures
    /// nil on paper: nothing to set there.
    let changed: (() -> Void)?

    /// Text lines that fit below the title of a tile.
    private var lines: Int {
        let height = CGFloat(rows) * (TileBoardSpec.rowHeight + TileBoardSpec.spacing) - 58 * scale
        return max(3, Int(height / (18.5 * scale)))
    }

    var body: some View {
        switch kind {
        case .income: BookRing(caption: "Einnahmen", groups: [.init(slices: figures.income)], lines: lines, personal: true)
        case .costs:
            BookRing(caption: "Kosten", groups: [.init(title: MonthMatrix.Section.fixed.title, slices: figures.fixed),
                                                 .init(title: MonthMatrix.Section.flexible.title, slices: figures.flexible)], lines: lines)
        case .persons:
            if figures.persons.count > 1 {
                BookRing(caption: "Kosten", groups: [.init(title: MonthMatrix.Section.fixed.title, slices: slices(\.fixed, strong: true)),
                                                     .init(title: MonthMatrix.Section.flexible.title, slices: slices(\.flexible, strong: false))],
                         lines: lines, sharesInGroup: true, personal: true)
            } else { hint }
        case .fixed: BookRing(caption: "Fixkosten", groups: [.init(slices: ranked(figures.fixed))], lines: lines)
        case .flexible: BookRing(caption: "Flexibel", groups: [.init(slices: ranked(figures.flexible))], lines: lines)
        case .months: months
        case .fixedBars: bars(ranked(figures.fixed))
        case .flexibleBars: bars(ranked(figures.flexible))
        case .left: line
        case .shares: if figures.persons.count > 1 { SharesTile(figures: figures, lines: lines, changed: changed) } else { hint }
        }
    }

    private var hint: some View {
        Text("Dafür braucht es zwei Personen. Lege in der Seitenleiste je Person eine Gruppe mit ihren Konten an.").appFont(.callout).foregroundStyle(Theme.secondary)
    }

    private func slices(_ value: KeyPath<PersonShare, Int64>, strong: Bool) -> [BookFigures.Slice] {
        figures.persons.filter { $0[keyPath: value] > 0 }.map {
            .init(id: "\(strong)" + $0.id, name: $0.person.name.isEmpty ? String(localized: "Ohne Person") : $0.person.name, cents: $0[keyPath: value],
                  hex: figures.palette.hex(person: $0.id, strong: strong))
        }
    }

    private func ranked(_ slices: [BookFigures.Slice]) -> [BookFigures.Slice] { slices.sorted { ($1.cents, $0.name) < ($0.cents, $1.name) } }

    private func bars(_ slices: [BookFigures.Slice]) -> some View {
        let room = max(2, Int(Double(lines) * 18.5 / 24))
        let shown = slices.count > room ? slices.prefix(room - 1) : slices[...], top = max(1, slices.first?.cents ?? 1)
        return Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
            ForEach(shown) { s in
                GridRow {
                    Text(s.name).lineLimit(1).truncationMode(.middle).sensitive(.labels)
                    GeometryReader { geo in
                        let width = max(2, (geo.size.width - 74 * scale) * CGFloat(s.cents) / CGFloat(top))
                        HStack(spacing: 8) {
                            UnevenRoundedRectangle(bottomTrailingRadius: 3, topTrailingRadius: 3).fill(Color(hex: s.hex)).frame(width: width)
                            Text(verbatim: MonthMatrixView.euro(s.cents) + " €").foregroundStyle(Theme.secondary).fixedSize()
                        }
                    }
                    .frame(height: 18 * scale).sensitive(.amounts)
                }
            }
            if shown.count < slices.count { MoreLines(count: slices.count - shown.count) }
        }
        .appFont(.callout, monospacedDigit: true)
    }

    private static let costs = Color(hex: "#E0A25A")
    private static let left = Color(hex: "#5B8FD0")

    private var months: some View {
        let none = [Int64](repeating: 0, count: 12)
        let fixed = figures.matrix[.fixed]?.months ?? none, flexible = figures.matrix[.flexible]?.months ?? none
        return VStack(alignment: .leading, spacing: 6) {
            Chart(0..<12, id: \.self) { m in
                BarMark(x: .value("Monat", MonthMatrixView.monthNames[m]), y: .value("Betrag", Double(max(0, fixed[m])) / 100)).foregroundStyle(Theme.accent)
                BarMark(x: .value("Monat", MonthMatrixView.monthNames[m]), y: .value("Betrag", Double(max(0, flexible[m])) / 100)).foregroundStyle(Theme.accent.opacity(0.4))
            }
            .chartLegend(.hidden).modifier(MonthAxes())
            HStack(spacing: 14) {
                legend(Text(MonthMatrix.Section.fixed.title), Theme.accent)
                legend(Text(MonthMatrix.Section.flexible.title), Theme.accent.opacity(0.4))
            }
        }
        .sensitive(.amounts)
    }

    private var line: some View {
        let none = [Int64](repeating: 0, count: 12), m = figures.matrix
        let fixed = m[.fixed]?.months ?? none, flexible = m[.flexible]?.months ?? none
        let series: [(id: String, values: [Int64], color: Color)] = [
            (String(localized: "Einnahmen"), m[.income]?.months ?? none, Theme.inflow),
            (String(localized: "Kosten"), (0..<12).map { fixed[$0] + flexible[$0] }, Self.costs),
            (String(localized: "Übrig"), m.left, Self.left),
        ]
        return VStack(alignment: .leading, spacing: 6) {
            Chart {
                ForEach(series, id: \.id) { s in
                    ForEach(0..<m.elapsed, id: \.self) { i in
                        LineMark(x: .value("Monat", MonthMatrixView.monthNames[i]), y: .value("Betrag", Double(s.values[i]) / 100), series: .value("Reihe", s.id))
                            .foregroundStyle(s.color).lineStyle(StrokeStyle(lineWidth: 2, lineJoin: .round))
                    }
                }
            }
            .chartXScale(domain: MonthMatrixView.monthNames).chartLegend(.hidden).modifier(MonthAxes())
            HStack(spacing: 14) { ForEach(series, id: \.id) { legend(Text(verbatim: $0.id), $0.color) } }
        }
        .sensitive(.amounts)
    }

    private func legend(_ title: Text, _ color: Color) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 9, height: 9)
            title.appFont(.caption).foregroundStyle(Theme.secondary)
        }
    }
}

/// What did not fit into the tile: a larger one shows it.
private struct MoreLines: View {
    let count: Int
    var body: some View { Text("\(count) weitere").appFont(.caption).foregroundStyle(Theme.secondary) }
}

/// Every month below its column, quiet lines behind.
private struct MonthAxes: ViewModifier {
    func body(content: Content) -> some View {
        content
            .chartXAxis { AxisMarks { v in AxisValueLabel { if let name = v.as(String.self) { Text(verbatim: name).font(.system(size: 9)).lineLimit(1).fixedSize() } } } }
            .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { v in
                AxisGridLine().foregroundStyle(Theme.border)
                AxisValueLabel { if let n = v.as(Double.self) { Text(verbatim: n.formatted(.number.precision(.fractionLength(0)))).font(.system(size: 9)) } }
            } }
            .padding(.top, 6).frame(maxHeight: .infinity)
    }
}

/// „Wer trägt wie viel?“: one bar per category, split among the persons.
private struct SharesTile: View {
    @Environment(\.textScale) private var scale
    let figures: BookFigures
    let lines: Int
    let changed: (() -> Void)?

    var body: some View {
        let persons = figures.persons
        let room = max(3, Int(Double(lines - 1) * 18.5 / 23)), all = figures.shares
        let rows = all.count > room ? Array(all.prefix(room - 1)) : all
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 14) {
                ForEach(persons) { p in
                    HStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 3).fill(Color(hex: figures.palette.hex(person: p.id))).frame(width: 9, height: 9)
                        Text(p.person.name.isEmpty ? String(localized: "Ohne Person") : p.person.name).sensitive(.personal)
                    }
                }
                Spacer()
                if let changed { SharedAccountsButton(data: figures.data, changed: changed) }
            }
            .appFont(.callout).foregroundStyle(Theme.secondary)
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                ForEach(rows) { row in
                    GridRow {
                        Text(row.name).fontWeight(row.bold ? .semibold : .regular).lineLimit(1).sensitive(row.bold ? [] : .labels)
                        bar(row, persons)
                        Text(verbatim: row.parts.map { MonthMatrixView.euro($0) + " €" }.joined(separator: " · "))
                            .foregroundStyle(Theme.secondary).fixedSize().sensitive(.amounts)
                    }
                }
                if rows.count < all.count { MoreLines(count: all.count - rows.count) }
            }
            .appFont(.callout, monospacedDigit: true)
        }
    }

    private func bar(_ row: BookFigures.Share, _ persons: [PersonShare]) -> some View {
        let parts = row.parts.map { max(0, $0) }, total = max(1, parts.reduce(0, +))
        return GeometryReader { geo in
            HStack(spacing: 0) {
                ForEach(persons.indices, id: \.self) { i in
                    let share = CGFloat(parts[i]) / CGFloat(total)
                    Rectangle().fill(Color(hex: figures.palette.hex(person: persons[i].id)))
                        .frame(width: geo.size.width * share)
                        .overlay(alignment: i == 0 ? .leading : .trailing) {
                            if geo.size.width * share > 38 * scale {
                                Text(verbatim: BookShare.percent(parts[i], of: total)).appFont(.caption, weight: row.bold ? .semibold : .regular, monospacedDigit: true)
                                    .foregroundStyle(Color(hex: "#1D1E20")).padding(.horizontal, 7)
                            }
                        }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 4))
        }
        .frame(height: 19 * scale).sensitive(.amounts)
        .accessibilityElement().accessibilityLabel(Text(row.name))
        .accessibilityValue(Text(verbatim: persons.indices.map { persons[$0].person.name + " " + BookShare.percent(parts[$0], of: total) }.joined(separator: ", ")))
    }
}

private struct SharedAccountsButton: View {
    @Environment(AppModel.self) private var model
    let data: MonthData
    let changed: () -> Void
    @State private var shows = false

    var body: some View {
        Button("Gemeinsames Konto …") { shows = true }.controlSize(.small)
            .capturablePopover(isPresented: $shows, arrowEdge: .bottom) {
                SharedAccountsForm(data: data, shared: data.shared) { new in
                    Task { await model.setSharedAccounts(new); changed() }
                }
            }
    }
}

/// Which accounts belong to several people and how their costs are shared.
struct SharedAccountsForm: View {
    @Environment(AppModel.self) private var model
    let data: MonthData
    @State var shared: SharedAccounts
    let save: (SharedAccounts) -> Void

    var body: some View {
        let accounts = model.allAccounts.filter { data.accounts[$0.id] != nil && data.accounts[$0.id] != .loans }
        let pair = data.persons.filter { p in data.accounts.keys.contains { data.accountPersons[$0] == p.key && !shared.accounts.contains($0) } }
        VStack(alignment: .leading, spacing: 8) {
            Text("Gemeinsame Konten").fontWeight(.semibold)
            ForEach(accounts, id: \.id) { a in
                Toggle(isOn: Binding(get: { shared.accounts.contains(a.id) }, set: { on in
                    if on { shared.accounts.insert(a.id) } else { shared.accounts.remove(a.id) }
                    save(shared)
                })) { Text(a.name).lineLimit(1).sensitive(.personal) }
                #if os(macOS)
                .toggleStyle(.checkbox)
                #endif
            }
            if shared.accounts.isEmpty {
                Text("Ohne Haken zählt, von wessen Konto bezahlt wurde.").foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Kosten daraus aufteilen").fontWeight(.semibold).padding(.top, 6)
                ForEach(SharedAccounts.Mode.allCases.filter { $0 != .fixed || pair.count == 2 }) { mode in
                    Button { shared.mode = mode; save(shared) } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Image(systemName: shared.mode == mode ? "largecircle.fill.circle" : "circle").foregroundStyle(shared.mode == mode ? Theme.accent : Theme.secondary)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(mode == .equal && pair.count == 2 ? String(localized: "Halb und halb") : mode.title)
                                if mode == .deposits { note("Wer mehr einzahlt, trägt mehr") }
                                if mode == .together { note("eigener Balkenteil „Gemeinsam“") }
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(shared.mode == mode ? .isSelected : [])
                    if mode == .fixed, shared.mode == .fixed {
                        Stepper(value: $shared.percent, in: 0...100, step: 5) {
                            Text(verbatim: "\(pair[0].name) \(shared.percent) % · \(pair[1].name) \(100 - shared.percent) %").monospacedDigit().sensitive(.personal)
                        }
                        .padding(.leading, 24).onChange(of: shared.percent) { save(shared) }
                    }
                }
            }
        }
        .appFont(.callout).padding(16).frame(width: 320, alignment: .leading)
    }

    private func note(_ text: LocalizedStringKey) -> some View { Text(text).appFont(.caption).foregroundStyle(Theme.secondary) }
}

/// All diagrams that are switched on, on one page across.
struct ChartsPrintPage: View {
    let tiles: [BoardTile<ChartKind>]
    let figures: BookFigures

    static let size = CGSize(width: 842, height: 595)

    var body: some View {
        let grid = TileBoardSpec.grid, sizes = tiles.map(\.size)
        let height = grid.frames(sizes, width: 1160).map(\.maxY).max() ?? 1
        // the height does not depend on the width: as wide as the page allows
        let width = min(1800, max(1100, height * (Self.size.width - 56) / (Self.size.height - 90)))
        let scale = min((Self.size.width - 56) / width, (Self.size.height - 90) / height)
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: String(localized: "Diagramme") + " " + String(figures.data.year)).font(.system(size: 18, weight: .bold))
            grid {
                ForEach(tiles) { tile in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(tile.kind.title).appFont(.body, weight: .semibold)
                        ChartTile(kind: tile.kind, rows: tile.size.rows, figures: figures, changed: nil)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .overlay(RoundedRectangle(cornerRadius: HomeTileLook.radius).strokeBorder(Theme.border, lineWidth: 1))
                    .homeSpan(tile.size)
                }
            }
            .frame(width: width, height: height)
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: width * scale, height: height * scale, alignment: .topLeading)
            Spacer(minLength: 0)
        }
        .foregroundStyle(.black).padding(28)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading).background(.white)
    }
}
