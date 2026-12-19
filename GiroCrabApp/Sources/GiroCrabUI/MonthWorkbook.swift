import Foundation

/// The Excel file of the Haushaltsbuch (docs/AUSWERTUNG_UI.md): the same table with formulas on the sheet
/// „Buchungen“, one sheet per person, charts, merchants and the Amazon orders.
enum MonthWorkbook {
    private typealias X = XLSXFile
    private static let first = 4, last = 15 // D … O = January … December
    private static let total = 17, average = 18, budget = 19, use = 20, left = 21 // Q … U

    static func file(_ source: MonthData, palette: BookPalette) -> XLSXFile {
        let data = distinct(source)
        var book = XLSXFile()
        let persons = data.persons.filter { !$0.name.isEmpty }
        let title = String(localized: "Haushaltsbuch \(String(data.year))")
        var names: [String] = []
        func name(_ wanted: String) -> String { let n = XLSXFile.sheetName(wanted, taken: names); names.append(n); return n }
        let main = name(title), charts = name(String(localized: "Diagramme")), merchants = name(String(localized: "Händler")), bookings = name(String(localized: "Buchungen"))
        let amazon = data.orders.isEmpty ? nil : name("Amazon")

        let matrix = data.matrix()
        let (sheet, places) = table(matrix, name: main, title: title, person: nil, data: data, bookings: bookings, palette: palette)
        book.sheets.append(sheet)
        if persons.count > 1 {
            for p in persons {
                book.sheets.append(table(data.matrix(person: p.key), name: name(p.name), title: "\(title) · \(p.name)", person: p, data: data, bookings: bookings, palette: palette).sheet)
            }
        }
        book.sheets.append(chartSheet(matrix, data: data, name: charts, main: main, bookings: bookings, places: places, palette: palette))
        if !data.merchants.isEmpty { book.sheets.append(merchantSheet(data, name: merchants, bookings: bookings)) }
        if let amazon { book.sheets.append(amazonSheet(data, name: amazon)) }
        book.sheets.append(bookingSheet(data, name: bookings))
        return book
    }

    private static func euros(_ cents: Int64) -> Double { Double(cents) / 100 }
    private static func col(_ n: Int) -> String { XLSXFile.column(n) }

    /// Text criterion of SUMIFS: `*`, `?` and `~` in a name mean themselves.
    private static func criterion(_ text: String) -> String {
        let safe = text.replacingOccurrences(of: "~", with: "~~").replacingOccurrences(of: "*", with: "~*").replacingOccurrences(of: "?", with: "~?")
        return "\"=" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// The formulas find their bookings by name, so two things of one name (ignoring case, as Excel does) get a number.
    static func distinct(_ data: MonthData) -> MonthData {
        var given: [String: String] = [:], taken: [String: Set<String>] = [:]
        func name(_ wanted: String, key: String, scope: String) -> String {
            let id = scope + "\n" + key
            if let known = given[id] { return known }
            var out = wanted, n = 2
            while !taken[scope, default: []].insert(out.lowercased()).inserted { out = "\(wanted) (\(n))"; n += 1 }
            given[id] = out
            return out
        }
        let entries = data.entries.map { e -> MonthMatrix.Entry in
            let person = MonthMatrix.Person(key: e.person.key, name: e.person.name.isEmpty ? "" : name(e.person.name, key: e.person.key, scope: "person"))
            let group = e.section == .income && !person.name.isEmpty ? person.name : name(e.group, key: e.groupKey, scope: e.section.rawValue)
            // one name per merchant, so the sheet „Händler“ finds its bookings
            let payee = e.payee.isEmpty ? "" : name(e.payee, key: e.merchantKey.isEmpty ? "-" + e.payee : e.merchantKey, scope: "payee")
            return .init(bookingID: e.bookingID, date: e.date, person: person, payee: payee, section: e.section, groupKey: e.groupKey, group: group,
                         itemKey: e.itemKey, item: name(e.item, key: e.itemKey, scope: "\(e.section.rawValue)/\(e.groupKey)"),
                         categoryID: e.categoryID, groupCategoryID: e.groupCategoryID, cents: e.cents, accountID: e.accountID, merchantKey: e.merchantKey)
        }
        var out = data
        out.entries = entries
        return out
    }

    // MARK: - The table

    /// Where the rows of the main table are, for the charts.
    private struct Places { var rows: [String: Int] = [:]; var left = 0 }

    private static func fill(_ s: MonthMatrix.Section) -> String {
        switch s {
        case .income: "C9E3CE"
        case .fixed: "C5D9EE"
        case .flexible: "F6E3B4"
        case .savings: "DCD3EE"
        }
    }

    private static func table(_ matrix: MonthMatrix, name: String, title: String, person: MonthMatrix.Person?, data: MonthData,
                              bookings: String, palette: BookPalette) -> (sheet: XLSXFile.Sheet, places: Places) {
        var sheet = XLSXFile.Sheet(name: name)
        sheet.widths = [1: 2.5, 2: 3, 3: 34, 16: 2, total: 14, average: 13, budget: 14, use: 11, left: 14]
        for c in first...last { sheet.widths[c] = 12 }
        sheet.freeze = (3, 4)
        let hasBudget = person == nil && matrix.hasBudget
        var places = Places()

        sheet.rows.append(.init(number: 2, cells: [.init(column: 2, value: .text(title), style: .init(bold: true, size: 18))], height: 26))
        sheet.rows.append(.init(number: 3, cells: [.init(column: 2, value: .text(String(localized: "Rechnet aus dem Blatt „Buchungen“. Mit 1, 2, 3 am linken Rand rollst du alles ein oder aus.")),
                                                         style: .init(italic: true, size: 10, color: "7F7F7F"))]))
        let head = XLSXFile.Style(bold: true, color: "FFFFFF", fill: "0070C0", centered: true)
        var cells = [X.Cell(column: 2, value: .text(String(localized: "Posten")), style: .init(bold: true, color: "FFFFFF", fill: "022873")),
                     X.Cell(column: 3, value: .blank, style: .init(fill: "022873"))]
        for m in 0..<12 {
            var s = head; s.number = .month
            cells.append(.init(column: first + m, value: .number(X.serial(String(format: "%04d-%02d-01", matrix.year, m + 1)) ?? 0), style: s))
        }
        var titles = [String(localized: "Summe"), String(localized: "Ø pro Monat")]
        if hasBudget { titles += [String(localized: "Budget"), String(localized: "Verbraucht"), String(localized: "Noch übrig")] }
        for (i, t) in titles.enumerated() { cells.append(.init(column: total + i, value: .text(t), style: head)) }
        sheet.rows.append(.init(number: 4, cells: cells, height: 22))

        var next = 5
        let source = XLSXFile.quoted(bookings)

        /// One line; `formula` gives the cell of a column.
        func add(_ row: MonthMatrix.Row, at n: Int, style base: X.Style, label: X.Style, column: Int, level: Int,
                 budgetFormula: String?, dot: X.Cell? = nil, formula: (String) -> String) {
            var line = [X.Cell(column: column, value: .text(row.name), style: label)]
            if column == 2 { line.append(.init(column: 3, value: .blank, style: base)) }
            var money = base; money.number = .euro
            for m in 0..<12 { line.append(.init(column: first + m, value: .formula(formula(col(first + m)), euros(row.months[m])), style: money)) }
            var sum = money; sum.bold = true
            line.append(.init(column: total, value: .formula("SUM(D\(n):O\(n))", euros(row.total)), style: sum))
            line.append(.init(column: average, value: .formula("Q\(n)/\(matrix.elapsed)", euros(row.total) / Double(matrix.elapsed)), style: money))
            if hasBudget {
                if let b = row.budget {
                    var input = money; if budgetFormula == nil { input.color = "0000FF" }
                    line.append(.init(column: budget, value: budgetFormula.map { .formula($0, euros(b)) } ?? .formula("\(euros(b / Int64(matrix.elapsed)))*\(matrix.elapsed)", euros(b)), style: input))
                    var percent = base; percent.number = .percent
                    line.append(.init(column: use, value: .formula("IF(S\(n)=0,0,Q\(n)/S\(n))", b == 0 ? 0 : Double(row.total) / Double(b)), style: percent))
                    line.append(.init(column: left, value: .formula("S\(n)-Q\(n)", euros(b - row.total)), style: money))
                } else {
                    for c in budget...left { line.append(.init(column: c, value: .blank, style: base)) }
                }
            }
            if let dot { line.insert(dot, at: 0) }
            sheet.rows.append(.init(number: n, cells: line, level: level))
            places.rows[row.id] = n
        }

        for section in matrix.rows {
            let color = fill(section.section), top = next
            next += 1
            var groupRows: [Int] = []
            for group in section.children {
                let g = next
                next += 1
                groupRows.append(g)
                /// SUMIFS over the bookings; costs are shown as positive amounts.
                func sums(_ row: MonthMatrix.Row, _ itemName: String?) -> (String) -> String {
                    // one person only: the kinds of income stand at the level of the groups
                    let kindOfIncome = row.section == .income && !row.isPerson
                    var conditions = "\(source)$C:$C,\(criterion(section.name))"
                    if !kindOfIncome { conditions += ",\(source)$D:$D,\(criterion(group.name))" }
                    if let item = itemName ?? (kindOfIncome ? row.name : nil) { conditions += ",\(source)$E:$E,\(criterion(item))" }
                    if let person { conditions += ",\(source)$B:$B,\(criterion(person.name))" }
                    return { c in
                        "\(section.section == .income ? "" : "-")SUMIFS(\(source)$G:$G,\(conditions),\(source)$A:$A,\">=\"&\(c)$4,\(source)$A:$A,\"<\"&EDATE(\(c)$4,1))"
                    }
                }
                let style = X.Style(line: true), label = X.Style(bold: true, line: true)
                let dot = XLSXFile.Cell(column: 2, value: .blank, style: .init(fill: String(palette.hex(group).dropFirst()), line: true))
                if group.children.isEmpty {
                    add(group, at: g, style: style, label: label, column: 3, level: 1, budgetFormula: nil, dot: dot, formula: sums(group, nil))
                } else {
                    let from = next
                    for item in group.children {
                        add(item, at: next, style: .init(line: true), label: .init(indent: 2, line: true), column: 3, level: 2, budgetFormula: nil,
                            formula: sums(item, item.name))
                        next += 1
                    }
                    let to = next - 1
                    let parts = group.children.compactMap(\.budget)
                    let fromParts = !parts.isEmpty && parts.reduce(0, +) == group.budget
                    add(group, at: g, style: style, label: label, column: 3, level: 1, budgetFormula: fromParts ? "SUM(S\(from):S\(to))" : nil, dot: dot) { "SUM(\($0)\(from):\($0)\(to))" }
                }
            }
            let bold = X.Style(bold: true, fill: color)
            func plus(_ c: String) -> String { groupRows.isEmpty ? "0" : groupRows.map { "\(c)\($0)" }.joined(separator: "+") }
            add(section, at: top, style: bold, label: .init(bold: true, size: 12, fill: color), column: 2, level: 0,
                budgetFormula: plus("S"), formula: plus) // only shown when every part has a budget
            if section.section == .flexible, next - 1 > top {
                let row = "$D\(top):$O\(top)"
                sheet.highlights.append(("D\(top):O\(next - 1)",
                                         "AND(COUNTIF(\(row),\">0\")>3,D\(top)>1.25*MEDIAN(IF(\(row)>0,\(row))),D\(top)-MEDIAN(IF(\(row)>0,\(row)))>25)"))
            }
        }

        // what is left
        next += 1
        let tops = matrix.rows.compactMap { r in places.rows[r.id].map { (r.section, $0) } }
        let rest = MonthMatrix.Row(id: "left", name: String(localized: "Übrig"), section: .income, level: 0, months: matrix.left)
        places.left = next
        add(rest, at: next, style: .init(bold: true, fill: "DDEBF7"), label: .init(bold: true, size: 12, fill: "DDEBF7"), column: 2, level: 0, budgetFormula: nil) { c in
            tops.map { ($0.0 == .income ? "+" : "-") + "\(c)\($0.1)" }.joined()
        }
        next += 2
        let note = X.Style(italic: true, size: 10, color: "7F7F7F")
        if person == nil {
            let all = data.entries.reduce(Int64(0)) { $0 + $1.cents }
            let good = String(localized: "stimmt"), bad = String(localized: "prüfen")
            sheet.rows.append(.init(number: next, cells: [
                .init(column: 3, value: .text(String(localized: "Kontrolle: alle Buchungen erfasst?")), style: .init()),
                .init(column: first, value: .textFormula("IF(ABS(SUM(\(source)$G:$G)-Q\(places.left))<0.005,\"\(good)\",\"\(bad)\")", all == matrix.left.reduce(0, +) ? good : bad), style: .init(bold: true)),
            ]))
            next += 1
        }
        var lines = [String(localized: "Umbuchungen zwischen eigenen Konten sind nicht enthalten."),
                     String(localized: "Orange: flexible Kosten, die deutlich höher waren als in einem üblichen Monat.")]
        if hasBudget { lines.append(String(localized: "Blau: Budget, frei änderbar.")) }
        if !data.otherCurrencies.isEmpty { lines.append(String(localized: "Nicht enthalten: Buchungen in \(data.otherCurrencies.joined(separator: ", "))")) }
        for l in lines { sheet.rows.append(.init(number: next, cells: [.init(column: 3, value: .text(l), style: note)])); next += 1 }
        return (sheet, places)
    }

    // MARK: - Charts

    private static func chartSheet(_ matrix: MonthMatrix, data: MonthData, name: String, main: String, bookings: String, places: Places,
                                   palette: BookPalette) -> XLSXFile.Sheet {
        var sheet = XLSXFile.Sheet(name: name)
        sheet.landscape = false
        let source = XLSXFile.quoted(main), own = XLSXFile.quoted(name), list = XLSXFile.quoted(bookings)
        for c in 1...20 { sheet.widths[c] = 12 }
        sheet.widths[1] = 30
        sheet.rows.append(.init(number: 1, cells: [.init(column: 1, value: .text(name + " " + String(matrix.year)), style: .init(bold: true, size: 18))], height: 26))
        let figures = BookFigures(data, palette: palette)
        let colors = BookFigures.monthColors
        func hex(_ h: String) -> String { String(h.dropFirst()) }
        func place(_ s: MonthMatrix.Section) -> Int? { places.rows[s.rawValue] }
        func total(_ s: MonthMatrix.Section) -> Int64 { matrix[s]?.total ?? 0 }

        var row = 100
        sheet.rows.append(.init(number: row - 1, cells: [.init(column: 1, value: .text(String(localized: "Zahlen zu den Diagrammen")), style: .init(bold: true))]))
        typealias Line = (name: X.Value, values: [X.Value])
        /// The figures behind a diagram: a title, then a name and its amounts per line.
        func block(_ title: String, _ columns: [String] = [], _ lines: [Line]) -> (head: Int, first: Int, last: Int) {
            sheet.rows.append(.init(number: row, cells: [.init(column: 1, value: .text(title), style: .init(bold: true))]
                + columns.enumerated().map { .init(column: $0.offset + 2, value: .text($0.element), style: .init(bold: true)) }))
            for (i, l) in lines.enumerated() {
                sheet.rows.append(.init(number: row + 1 + i, cells: [.init(column: 1, value: l.name, style: .init())]
                    + l.values.enumerated().map { .init(column: $0.offset + 2, value: $0.element, style: .init(number: .euro)) }))
            }
            defer { row += lines.count + 2 }
            return (row, row + 1, row + lines.count)
        }
        // two diagrams side by side
        var slot = 0
        func add(_ kind: X.Chart.Kind, _ title: String, _ series: [X.Chart.Series], points: [String] = []) {
            sheet.charts.append(.init(kind: kind, title: title, series: series, pointColors: points,
                                      at: (slot % 2 == 0 ? 0 : 5, 2 + slot / 2 * 19), size: (slot % 2 == 0 ? 5 : 6, 18)))
            slot += 1
        }
        func simple(_ kind: X.Chart.Kind, _ title: String, _ b: (head: Int, first: Int, last: Int), _ points: [String]) {
            add(kind, title, [.init(name: "\(own)$A$\(b.head)", categories: "\(own)$A$\(b.first):$A$\(b.last)", values: "\(own)$B$\(b.first):$B$\(b.last)",
                                    color: points.first ?? "5B8DB8")], points: points)
        }
        func lines(_ s: MonthMatrix.Section) -> [(line: Line, hex: String)] {
            (matrix[s]?.children ?? []).filter { $0.total > 0 }.compactMap { r in
                places.rows[r.id].map { ((.textFormula("\(source)C\($0)", r.name), [.formula("\(source)Q\($0)", euros(r.total))]), hex(palette.hex(r))) }
            }
        }
        func sum(_ s: MonthMatrix.Section, person: String? = nil, group: String? = nil, item: String? = nil) -> String {
            var c = "\(list)$C:$C,\(criterion(s.title))"
            if let person { c += ",\(list)$B:$B,\(criterion(person))" }
            if let group { c += ",\(list)$D:$D,\(criterion(group))" }
            if let item { c += ",\(list)$E:$E,\(criterion(item))" }
            return "SUMIFS(\(list)$G:$G,\(c))"
        }

        // where the money comes from
        let several = data.persons.count > 1
        let income = figures.income.map { slice -> Line in
            let p = data.persons.first { slice.id.hasPrefix($0.key + "/") }, kind = String(slice.id.dropFirst((p?.key.count ?? 0) + 1))
            return (.text(slice.name), [.formula(sum(.income, person: several ? p?.name : nil, item: kind), euros(slice.cents))])
        }
        if !income.isEmpty { simple(.pie, ChartKind.income.title, block(MonthMatrix.Section.income.title, [], income), figures.income.map { hex($0.hex) }) }
        let fixed = lines(.fixed), flexible = lines(.flexible)
        if !(fixed + flexible).isEmpty {
            simple(.pie, ChartKind.costs.title, block(ChartKind.costs.title, [], (fixed + flexible).map(\.line)), (fixed + flexible).map(\.hex))
        }
        let ranges = [(fixed, MonthMatrix.Section.fixed), (flexible, .flexible)].filter { !$0.0.isEmpty }.map { (block($0.1.title, [], $0.0.map(\.line)), $0.0.map(\.hex), $0.1) }
        for (b, points, s) in ranges { simple(.pie, s == .fixed ? ChartKind.fixed.title : ChartKind.flexible.title, b, points) }
        for (b, points, s) in ranges { simple(.bars, s == .fixed ? ChartKind.fixedBars.title : ChartKind.flexibleBars.title, b, points) }

        // who bears how much; shared accounts are split by the app, so these are its amounts
        let persons = figures.persons
        if persons.count > 1 {
            let split = !data.shared.accounts.isEmpty
            func value(_ cents: Int64, _ formula: String) -> X.Value { split ? .number(euros(cents)) : .formula(formula, euros(cents)) }
            func person(_ p: PersonShare) -> String { p.person.name }
            let parts = persons.map { p -> (Line, String) in
                ((.text(MonthMatrix.Section.fixed.title + " · " + person(p)), [value(p.fixed, "-" + sum(.fixed, person: person(p)))]), hex(palette.hex(person: p.id)))
            } + persons.map { p -> (Line, String) in
                ((.text(MonthMatrix.Section.flexible.title + " · " + person(p)), [value(p.flexible, "-" + sum(.flexible, person: person(p)))]), hex(palette.hex(person: p.id, strong: false)))
            }
            simple(.pie, ChartKind.persons.title, block(ChartKind.persons.title, [], parts.map(\.0)), parts.map(\.1))
            let rows = figures.shares.map { share -> Line in
                (.text(share.name), persons.enumerated().map { i, p in
                    let formula: String
                    switch share.id {
                    case "income": formula = sum(.income, person: person(p))
                    case "costs": formula = "-" + sum(.fixed, person: person(p)) + "-" + sum(.flexible, person: person(p))
                    default:
                        formula = [MonthMatrix.Section.fixed, .flexible].compactMap { s in
                            matrix[s]?.children.first { BookPalette.key($0) == share.id }.map { "-" + sum(s, person: person(p), group: $0.name) }
                        }.joined()
                    }
                    return value(share.parts[i], formula.isEmpty ? "0" : formula)
                })
            }
            let b = block(ChartKind.shares.title, persons.map(person), rows)
            add(.shares, ChartKind.shares.title, persons.indices.map { i in
                let c = col(i + 2)
                return .init(name: "\(own)$\(c)$\(b.head)", categories: "\(own)$A$\(b.first):$A$\(b.last)", values: "\(own)$\(c)$\(b.first):$\(c)$\(b.last)",
                             color: hex(palette.hex(person: persons[i].id)))
            })
        }

        // month by month
        let months = "\(source)$D$4:$O$4"
        func series(_ n: Int, _ color: String) -> X.Chart.Series {
            .init(name: "\(source)$B$\(n)", categories: months, values: "\(source)$D$\(n):$O$\(n)", color: color)
        }
        add(.stackedColumns, ChartKind.months.title, (place(.fixed).map { [series($0, colors.fixed)] } ?? []) + (place(.flexible).map { [series($0, colors.flexible)] } ?? []))
        let costs = (0..<12).map { (matrix[.fixed]?.months[$0] ?? 0) + (matrix[.flexible]?.months[$0] ?? 0) }
        let b = block(ChartKind.left.title, [], [(.text(String(localized: "Kosten")), costs.indices.map { m in
            let refs = [place(.fixed), place(.flexible)].compactMap { $0 }.map { "\(source)\(col(first + m))\($0)" }
            return .formula(refs.isEmpty ? "0" : refs.joined(separator: "+"), euros(costs[m]))
        })])
        add(.line, ChartKind.left.title, (place(.income).map { [series($0, colors.income)] } ?? [])
            + [.init(name: "\(own)$A$\(b.first)", categories: months, values: "\(own)$B$\(b.first):$M$\(b.first)", color: colors.costs), series(places.left, colors.left)])
        return sheet
    }

    private static func merchantSheet(_ data: MonthData, name: String, bookings: String) -> XLSXFile.Sheet {
        var sheet = XLSXFile.Sheet(name: name)
        sheet.widths = [1: 36, 2: 24, 15: 14]
        for c in 3...14 { sheet.widths[c] = 12 }
        sheet.freeze = (1, 1)
        let head = XLSXFile.Style(bold: true, color: "FFFFFF", fill: "022873")
        var cells = listHead([String(localized: "Händler"), String(localized: "Kategorie")])
        for m in 0..<12 {
            var s = head; s.number = .month; s.centered = true
            cells.append(.init(column: 3 + m, value: .number(X.serial(String(format: "%04d-%02d-01", data.year, m + 1)) ?? 0), style: s))
        }
        cells.append(.init(column: 15, value: .text(String(localized: "Summe")), style: head))
        sheet.rows.append(.init(number: 1, cells: cells))
        let list = XLSXFile.quoted(bookings), shown = data.merchants.filter { !$0.name.isEmpty }
        for (i, m) in shown.enumerated() {
            let n = i + 2
            var line: [X.Cell] = [.init(column: 1, value: .text(m.name), style: .init(line: true)), .init(column: 2, value: .text(m.category), style: .init(line: true))]
            for k in 0..<12 {
                let c = col(3 + k)
                func part(_ s: MonthMatrix.Section) -> String {
                    "-SUMIFS(\(list)$G:$G,\(list)$F:$F,\(criterion(m.name)),\(list)$C:$C,\(criterion(s.title)),\(list)$A:$A,\">=\"&\(c)$1,\(list)$A:$A,\"<\"&EDATE(\(c)$1,1))"
                }
                line.append(.init(column: 3 + k, value: .formula(part(.fixed) + part(.flexible), euros(m.months[k])), style: .init(number: .euro, line: true)))
            }
            line.append(.init(column: 15, value: .formula("SUM(C\(n):N\(n))", euros(m.total)), style: .init(bold: true, number: .euro, line: true)))
            sheet.rows.append(.init(number: n, cells: line))
        }
        sheet.autoFilter = "A1:O\(max(2, shown.count + 1))"
        return sheet
    }

    // MARK: - Lists

    private static func listHead(_ titles: [String]) -> [X.Cell] {
        titles.enumerated().map { .init(column: $0.offset + 1, value: .text($0.element), style: .init(bold: true, color: "FFFFFF", fill: "022873")) }
    }

    private static func bookingSheet(_ data: MonthData, name: String) -> XLSXFile.Sheet {
        var sheet = XLSXFile.Sheet(name: name)
        sheet.widths = [1: 12, 2: 14, 3: 20, 4: 26, 5: 26, 6: 36, 7: 14]
        sheet.freeze = (0, 1)
        sheet.rows.append(.init(number: 1, cells: listHead([String(localized: "Datum"), String(localized: "Person"), String(localized: "Bereich"), String(localized: "Gruppe"),
                                                            String(localized: "Posten"), String(localized: "Empfänger / Auftraggeber"), String(localized: "Betrag")])))
        for (i, e) in data.entries.sorted(by: { ($0.date, $0.bookingID) < ($1.date, $1.bookingID) }).enumerated() {
            sheet.rows.append(.init(number: i + 2, cells: [
                .init(column: 1, value: X.serial(e.date).map { .number($0) } ?? .text(e.date), style: .init(number: .date)),
                .init(column: 2, value: .text(e.person.name), style: .init(indent: 1)), .init(column: 3, value: .text(e.section.title), style: .init()),
                .init(column: 4, value: .text(e.group), style: .init()), .init(column: 5, value: .text(e.item), style: .init()),
                .init(column: 6, value: .text(e.payee), style: .init()), .init(column: 7, value: .number(euros(e.cents)), style: .init(number: .euro)),
            ]))
        }
        sheet.autoFilter = "A1:G\(max(2, data.entries.count + 1))"
        return sheet
    }

    private static func amazonSheet(_ data: MonthData, name: String) -> XLSXFile.Sheet {
        var sheet = XLSXFile.Sheet(name: name)
        sheet.widths = [1: 12, 2: 14, 3: 70, 4: 14, 5: 3, 6: 12, 7: 14, 8: 14, 9: 12]
        sheet.rows.append(.init(number: 1, cells: [.init(column: 1, value: .text("Amazon \(data.year)"), style: .init(bold: true, size: 18))], height: 26))
        let source = data.ordersFromAccount
            ? String(localized: "Deine Bestellungen. Nur zum Aufschlüsseln: Im Haushaltsbuch zählt die Abbuchung vom Konto.")
            : String(localized: "Zahlungen an Amazon. Sie sind im Haushaltsbuch schon enthalten. Mit verbundenem Amazon-Konto stehen hier die Artikel.")
        sheet.rows.append(.init(number: 2, cells: [.init(column: 1, value: .text(source), style: .init(italic: true, size: 10, color: "7F7F7F"))]))
        let start = 5, end = start + data.orders.count - 1
        let left = listHead([String(localized: "Datum"), String(localized: "Person"), data.ordersFromAccount ? String(localized: "Artikel") : String(localized: "Verwendungszweck"), String(localized: "Betrag")])
        let right = listHead([String(localized: "Monat"), String(localized: "Ausgegeben"), String(localized: "Erstattet"), String(localized: "Anzahl")]).map { X.Cell(column: $0.column + 5, value: $0.value, style: $0.style) }
        sheet.rows.append(.init(number: 4, cells: left + right))
        var byRow: [Int: [X.Cell]] = [:]
        for (i, o) in data.orders.enumerated() {
            byRow[start + i] = [.init(column: 1, value: X.serial(o.date).map { .number($0) } ?? .text(o.date), style: .init(number: .date)),
                                .init(column: 2, value: .text(o.person), style: .init(indent: 1)), .init(column: 3, value: .text(o.text), style: .init()),
                                .init(column: 4, value: .number(euros(o.cents)), style: .init(number: .euro))]
        }
        for m in 0..<12 {
            let r = start + m, month = data.orders.filter { $0.date.dropFirst(5).prefix(2) == String(format: "%02d", m + 1) }
            let when = "$A$\(start):$A$\(end),\">=\"&F\(r),$A$\(start):$A$\(end),\"<\"&EDATE(F\(r),1)", amounts = "$D$\(start):$D$\(end)"
            byRow[r, default: []] += [
                .init(column: 6, value: .number(X.serial(String(format: "%04d-%02d-01", data.year, m + 1)) ?? 0), style: .init(number: .month, line: true)),
                .init(column: 7, value: .formula("SUMIFS(\(amounts),\(when),\(amounts),\">0\")", euros(month.filter { $0.cents > 0 }.reduce(0) { $0 + $1.cents })), style: .init(number: .euro, line: true)),
                .init(column: 8, value: .formula("-SUMIFS(\(amounts),\(when),\(amounts),\"<0\")", euros(-month.filter { $0.cents < 0 }.reduce(0) { $0 + $1.cents })), style: .init(number: .euro, line: true)),
                .init(column: 9, value: .formula("COUNTIFS(\(when),\(amounts),\">0\")", Double(month.filter { $0.cents > 0 }.count)), style: .init(line: true)),
            ]
        }
        let r = start + 12, paid = data.orders.filter { $0.cents > 0 }
        byRow[r, default: []] += [.init(column: 6, value: .text(String(localized: "Summe")), style: .init(bold: true, fill: "DDEBF7")),
                                  .init(column: 7, value: .formula("SUM(G\(start):G\(r - 1))", euros(paid.reduce(0) { $0 + $1.cents })), style: .init(bold: true, fill: "DDEBF7", number: .euro)),
                                  .init(column: 8, value: .formula("SUM(H\(start):H\(r - 1))", euros(-data.orders.filter { $0.cents < 0 }.reduce(0) { $0 + $1.cents })), style: .init(bold: true, fill: "DDEBF7", number: .euro)),
                                  .init(column: 9, value: .formula("SUM(I\(start):I\(r - 1))", Double(paid.count)), style: .init(bold: true, fill: "DDEBF7"))]
        sheet.rows += byRow.map { .init(number: $0.key, cells: $0.value) }
        let own = XLSXFile.quoted(name)
        sheet.charts.append(.init(kind: .stackedColumns, title: String(localized: "Amazon je Monat"),
                                  series: [.init(name: "\(own)$G$4", categories: "\(own)$F$\(start):$F$\(r - 1)", values: "\(own)$G$\(start):$G$\(r - 1)", color: "ED7D31")],
                                  at: (10, 3), size: (9, 17)))
        return sheet
    }
}
