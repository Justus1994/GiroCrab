import XCTest
import SwiftUI
@testable import GiroCrabUI
import GiroCrabCore

/// „Haushaltsbuch“ (docs/AUSWERTUNG_UI.md): where a booking lands, the sums and the Excel file.
// test: serial-defaults
final class MonthMatrixTests: XCTestCase {
    /// The small demo saves periods and the opening balance: the next test must not inherit them.
    override func tearDown() {
        for key in ["period.byCategory", AppModel.openingBalanceKey, AppModel.singlePeriodKey, AppModel.subcategoryPeriodsKey] {
            AppDefaults.store.removeObject(forKey: key)
        }
    }

    private func category(_ id: Int64, _ name: String, parent: Int64? = nil) -> GiroCrabCore.Category {
        GiroCrabCore.Category(id: id, parentId: parent, name: name, editName: name, sfSymbol: "tag", colorHex: "", sortOrder: 0, depth: 0, path: name,
                              ownTotalCents: 0, totalCents: 0, transactionCount: 0, budgetCents: nil, role: nil, effectiveRole: .consumption, inheritedRole: .consumption)
    }

    private var tree: [GiroCrabCore.Category] {
        [category(1, "1.0 Buchungen"), category(2, "1.1 Einnahmen", parent: 1), category(3, "Gehalt", parent: 2),
         category(4, "1.2 Ausgaben", parent: 1), category(5, "Wohnen", parent: 4), category(6, "Strom", parent: 5),
         category(7, "Mobilität", parent: 4), category(8, "Tanken", parent: 7), category(9, "Deutschlandticket", parent: 7), category(10, "Freizeit", parent: 4)]
    }

    private let anton = MonthMatrix.Person(key: "a", name: "Anton"), erika = MonthMatrix.Person(key: "e", name: "Erika")

    private func spent(_ cents: Int64, _ category: Int64?, month: Int = 1, person: MonthMatrix.Person? = nil) -> MonthClassifier.Input {
        .init(date: String(format: "2026-%02d-05", month), person: person ?? anton, categoryID: category, expense: -cents)
    }

    func testKindsOfIncomeAreReadFromTheBooking() {
        func kind(_ text: String, _ category: String? = nil, salary: Bool = false) -> String {
            MonthClassifier.incomeKind(text: text, category: category, isSalary: salary)
        }
        XCTAssertEqual(kind("Bundesagentur für Arbeit - Familienkasse KG123"), "Kindergeld")
        XCTAssertEqual(kind("Familienkasse Kinderzuschlag"), "Kinderzuschlag")
        XCTAssertEqual(kind("Landeshauptstadt ELTERNGELD 03/26", "Sonstige Einnahmen"), "Elterngeld")
        XCTAssertEqual(kind("Stadtkasse Wohngeld April"), "Wohngeld")
        XCTAssertEqual(kind("TechNova GmbH", "Gehalt"), "Lohn")
        XCTAssertEqual(kind("TechNova GmbH", salary: true), "Lohn")
        XCTAssertEqual(kind("Verein", "Sponsoring", salary: true), "Sponsoring", "the user's own category is the better word")
        XCTAssertEqual(kind("Irgendwer", "Sonstige Einnahmen"), "Sonstige Einnahmen")
    }

    func testFixedAndFlexibleCostsBelowOneCategoryForEverything() {
        let c = MonthClassifier(categories: tree)
        func place(_ id: Int64?) -> [String] { c.entries(spent(100, id)).flatMap { [$0.section.rawValue, $0.group, $0.item] } }
        XCTAssertEqual(place(6), ["fixed", "Wohnen", "Strom"])
        XCTAssertEqual(place(8), ["flexible", "Mobilität", "Tanken"])
        XCTAssertEqual(place(9), ["fixed", "Mobilität", "Deutschlandticket"])
        XCTAssertEqual(place(10), ["flexible", "Freizeit", "Freizeit"])
        XCTAssertEqual(place(nil)[0], "flexible")
    }

    func testTheUsersChoiceWinsAndCountsForSubcategories() {
        let choice: [Int64: Bool] = [7: true, 6: false]
        let c = MonthClassifier(categories: tree, overrides: MonthClassifier.decode(MonthClassifier.encode(choice)))
        XCTAssertEqual(c.entries(spent(100, 8))[0].section, .fixed)
        XCTAssertEqual(c.entries(spent(100, 6))[0].section, .flexible)
        XCTAssertEqual(MonthClassifier.decode("kaputt;3=f"), [3: true])
    }

    func testShortWordsMustStandAlone() {
        XCTAssertNil(MonthClassifier.guess("Gastronomie"))
        XCTAssertNil(MonthClassifier.guess("Beratung"))
        XCTAssertEqual(MonthClassifier.guess("Strom & Gas"), true)
        XCTAssertEqual(MonthClassifier.guess("Abos"), true)
    }

    private func matrix(person: String? = nil) -> MonthMatrix {
        let c = MonthClassifier(categories: tree)
        var inputs = [spent(5_000, 6), spent(5_200, 6, month: 2), spent(3_000, 8, month: 2, person: erika), spent(-500, 8, month: 2)]
        inputs.append(.init(date: "2026-01-01", person: anton, categoryID: 3, income: 300_000))
        inputs.append(.init(date: "2026-01-09", person: erika, text: "Familienkasse", income: 25_900))
        let all = inputs.flatMap { c.entries($0) }
        return MonthMatrix(year: 2026, elapsed: 2, entries: person == nil ? all : all.filter { $0.person.key == person }, budgets: [6: 6_000])
    }

    func testSumsPersonsAndBudget() {
        let m = matrix()
        XCTAssertEqual(m[.income]?.children.map(\.name), ["Anton", "Erika"])
        XCTAssertEqual(m[.income]?.children.last?.total, 25_900)
        XCTAssertEqual(m[.fixed]?.total, 10_200)
        XCTAssertEqual(m[.fixed]?.budget, 12_000, "monthly budget for the two months so far")
        XCTAssertEqual(m[.flexible]?.months[1], 2_500, "what came back lowers the costs")
        XCTAssertEqual(m.left[0], 320_900)
        XCTAssertEqual(matrix(person: "e")[.income]?.children.map(\.name), ["Kindergeld"], "one person: the kinds directly")
    }

    func testOnlyFlexibleCostsHaveOutliers() {
        var months = [Int64](repeating: 10_000, count: 12)
        months[6] = 30_000
        func row(_ s: MonthMatrix.Section) -> MonthMatrix.Row { .init(id: "x", name: "x", section: s, level: 1, months: months) }
        XCTAssertEqual(row(.flexible).outliers, [6])
        XCTAssertEqual(row(.fixed).outliers, [])
    }

    func testElapsedMonths() {
        let now = ISO8601DateFormatter().date(from: "2026-03-10T12:00:00Z")!
        XCTAssertEqual(MonthMatrix.elapsedMonths(year: 2026, now: now), 3)
        XCTAssertEqual(MonthMatrix.elapsedMonths(year: 2025, now: now), 12)
    }

    func testOrderFollowsTheSidebar() {
        let c = MonthClassifier(categories: tree)
        let entries = [spent(100, 10), spent(900, 8), spent(500, 6)].flatMap { c.entries($0) }
        let m = MonthMatrix(year: 2026, elapsed: 1, entries: entries, budgets: [:], order: ["10": 1, "7": 2])
        XCTAssertEqual(m[.flexible]?.children.map(\.name), ["Freizeit", "Mobilität"], "not by amount")
    }

    // MARK: - What counts, who bears what

    private func book(_ inputs: [(MonthClassifier.Input, Int64)], accounts: [Int64: BookAccounts], shared: SharedAccounts = .init()) -> MonthData {
        let c = MonthClassifier(categories: tree)
        let entries = inputs.flatMap { input, account -> [MonthMatrix.Entry] in
            var i = input
            i.accountID = account
            return c.entries(i)
        }
        return MonthData(year: 2026, elapsed: 12, entries: entries, budgets: [:], overrides: [:], orders: [], ordersFromAccount: false, otherCurrencies: [],
                         accounts: accounts, shared: shared)
    }

    func testOnlyTickedAccountsCount() {
        var saving = spent(40_000, nil)
        saving.isSaving = true
        let data = book([(spent(100, 10), 1), (spent(200, 10), 2), (saving, 1)], accounts: [1: .giro, 2: .cash])
        XCTAssertEqual(data.counting([.giro]).entries.map(\.cents), [-100], "savings are no item while savings accounts are left out")
        XCTAssertEqual(data.counting([.giro, .cash, .savings]).entries.count, 3)
        XCTAssertEqual(data.counting([.loans]).entries.count, 2, "a choice without any account counts them all")
        XCTAssertTrue(data.ignores([.loans]))
        XCTAssertEqual(BookAccounts.decode(BookAccounts.encode([.cash, .giro])), [.cash, .giro])
    }

    func testSharedAccountIsSplitToTheCent() {
        func shares(_ mode: SharedAccounts.Mode, percent: Int = 50) -> [String: Int64] {
            var data = book([(spent(100, 10), 1), (spent(50, 10, person: erika), 2), (spent(1_001, 10), 3)], accounts: [1: .giro, 2: .giro, 3: .giro],
                            shared: .init(accounts: [3], mode: mode, percent: percent))
            data.deposits = [3: ["a": 300, "e": 100]]
            return Dictionary(uniqueKeysWithValues: data.shares(data.shared).map { ($0.id, $0.costs) })
        }
        XCTAssertEqual(shares(.deposits), ["a": 851, "e": 300])
        XCTAssertEqual(shares(.equal).values.reduce(0, +), 1_151)
        XCTAssertEqual(shares(.fixed, percent: 60), ["a": 701, "e": 450])
        XCTAssertEqual(shares(.together), ["a": 100, "e": 50, "shared": 1_001])
        let coded = SharedAccounts(accounts: [3], mode: .fixed, percent: 60)
        XCTAssertEqual(SharedAccounts.decode(coded.encoded), coded)
        XCTAssertEqual(SharedAccounts.decode("kaputt"), .init())
    }

    func testMerchantsByAmount() {
        var a = spent(100, 10), b = spent(900, 8, month: 2)
        a.merchantKey = "kino"; a.payee = "Kino"; b.merchantKey = "tank"; b.payee = "Tankstelle"
        let m = book([(a, 1), (b, 1)], accounts: [1: .giro]).merchants
        XCTAssertEqual(m.map(\.name), ["Tankstelle", "Kino"])
        XCTAssertEqual(m[0].months[1], 900)
        XCTAssertEqual(m[0].category, "Mobilität")
    }

    func testOneColourPerCategory() {
        let data = book([(spent(100, 9), 1), (spent(200, 8), 1), (spent(300, 6), 1)], accounts: [1: .giro])
        let palette = BookPalette(data), m = data.matrix()
        let fixed = m[.fixed]!.children.first { $0.name == "Mobilität" }!, flexible = m[.flexible]!.children[0]
        let hue = BookPalette.hues.first { $0.strong == palette.hex(fixed) }
        XCTAssertEqual(hue?.light, palette.hex(flexible))
    }

    func testTabsAreRestored() {
        for tab in [AnalysisTab.book, .charts, .merchants, .expenses, .income, .statement, .bank, .person("a:b"), .pinned(2)] {
            XCTAssertEqual(AnalysisTab(raw: tab.raw), tab)
        }
        XCTAssertEqual(AnalysisTab(raw: "x"), .book)
    }

    // MARK: - Check against the bank

    /// 1.000 € every day of the year, calculated.
    private func check(_ notes: [(String, Int64)], accepted: [String: Int64] = [:], sameDay: [Int64] = []) -> AccountCheck {
        AccountCheck(account: 1, year: 2026, today: "2026-04-10", observations: notes.map { .init(date: $0.0, cents: $0.1) }, accepted: accepted,
                     history: { _ in 100_000 }, sameDay: { _ in sameDay })
    }

    func testCheckFindsTheMonthOfADifference() {
        let c = check([("2025-12-31", 103_000), ("2026-01-31", 103_000), ("2026-02-28", 100_000), ("2026-04-10", 100_000)])
        XCTAssertEqual(Array(c.difference.prefix(5)), [0, -3_000, 0, 0, nil], "March lies between two notes that agree")
        XCTAssertEqual(c.bank[1], 103_000)
        XCTAssertEqual(c.bank[2], 100_000)
        XCTAssertNil(c.bank[5], "May has not come yet")
        let all = BookCheck([c], left: Array(repeating: 0, count: 12))
        XCTAssertEqual(Array(all.state.prefix(5)), [.fits, .differs, .fits, .fits, .unknown])
        XCTAssertEqual(all.expected[1], 103_000)
        XCTAssertEqual(BookCheck([check([("2025-12-31", 103_000), ("2026-01-31", 100_000)], accepted: ["2026-01": -3_000])], left: Array(repeating: 0, count: 12)).state[0], .accepted)
    }

    func testCheckNeedsAnEarlierNote() {
        XCTAssertTrue(check([("2026-04-10", 100_000)]).difference.allSatisfy { $0 == nil })
        XCTAssertNil(check([("2026-01-31", 103_000), ("2026-04-10", 100_000)]).difference[1], "somewhere between January and April")
        XCTAssertEqual(check([("2026-01-31", 103_000), ("2026-04-10", 100_000)]).difference[3], -3_000)
    }

    /// Fetched at noon, booked in the evening: no difference.
    func testBookingsOfTheSameDayAreNoDifference() {
        let c = check([("2026-01-31", 100_000), ("2026-02-28", 105_000), ("2026-04-10", 100_000)], sameDay: [2_000, -5_000])
        XCTAssertEqual(Array(c.difference.prefix(4)), [nil, 0, 0, 0])
    }

    func testBankBookKeepsTheLastNoteOfAMonth() {
        var b = BankBook()
        b.note(.init(date: "2026-01-20", cents: 1), account: 7)
        b.note(.init(date: "2026-01-30", cents: 2), account: 7)
        b.note(.init(date: "2026-01-25", cents: 3), account: 7)
        XCTAssertEqual(b.observations(7), [.init(date: "2026-01-30", cents: 2)])
        XCTAssertEqual(BankBook.decode(b.encoded), b)
        XCTAssertEqual(AccountCheck.lastDay("2028-02"), "2028-02-29")
    }

    // MARK: - Excel

    func testExcelBasics() {
        XCTAssertEqual(XLSXFile.column(1), "A")
        XCTAssertEqual(XLSXFile.column(27), "AA")
        XCTAssertEqual(XLSXFile.serial("2026-01-01"), 46023)
        XCTAssertEqual(XLSXFile.crc32(Data("123456789".utf8)), 0xCBF4_3926)
        XCTAssertEqual(XLSXFile.sheetName("a/b", taken: ["A B"]), "a b 2")
        XCTAssertEqual(XLSXFile.escape("<A & \"B\">\u{1}"), "&lt;A &amp; &quot;B&quot;&gt;")
    }

    /// Text from a bank must never become a formula.
    func testPayeeIsTextNotFormula() {
        let c = MonthClassifier(categories: tree)
        var b = spent(100, 10)
        b.payee = "=HYPERLINK(\"x\")"
        let data = MonthData(year: 2026, elapsed: 12, entries: c.entries(b), budgets: [:], overrides: [:], orders: [], ordersFromAccount: false, otherCurrencies: [])
        let sheet = MonthWorkbook.file(data, palette: BookPalette(data)).sheets.last!
        XCTAssertTrue(sheet.rows.contains { $0.cells.contains { $0.value == .text("=HYPERLINK(\"x\")") } })
    }

    func testSameNamesStayApart() {
        let twins = tree + [category(11, "freizeit", parent: 4)]
        let c = MonthClassifier(categories: twins)
        let data = MonthData(year: 2026, elapsed: 12, entries: c.entries(spent(100, 10)) + c.entries(spent(200, 11)), budgets: [:], overrides: [:],
                             orders: [], ordersFromAccount: false, otherCurrencies: [])
        XCTAssertEqual(MonthWorkbook.distinct(data).entries.map(\.group), ["Freizeit", "freizeit (2)"])
    }

    /// The table adds up to what the core counts as income and expense.
    @MainActor
    func testDemoYearMatchesTheCore() async throws {
        for (name, arguments) in [("klein", ["--demo-seed", "--demo-small"]), ("jahr", ["--demo-seed", "--demo-small", "--demo-year"]), ("gross", ["--demo-seed"])] { try await check(arguments, name: name) }
    }

    @MainActor
    private func check(_ arguments: [String], name: String) async throws {
        let model = AppModel(options: LaunchOptions(arguments: arguments, environment: [:]))
        let year = Calendar.current.component(.year, from: Date())
        let loaded = await model.loadMonthData(year: year)
        let data = try XCTUnwrap(loaded)
        XCTAssertFalse(data.entries.isEmpty)
        let accounts = model.allAccounts.filter { $0.kind != .order }.map(\.id)
        let page = try await model.vaultOffMain {
            try $0.listTransactions(filter: BookingFilter(
                accountIds: accounts, categoryId: nil, includeSubcategories: true, uncategorizedOnly: false, search: nil,
                dateFrom: "\(year)-01-01", dateTo: "\(year)-12-31", limit: 1, offset: 0, scope: .all, merchantKey: nil,
                direction: .all, checked: nil, wholeDays: false))
        }
        let sums = try XCTUnwrap(page)
        XCTAssertEqual(data.matrix()[.income]?.total, sums.incomeCents)
        XCTAssertEqual(data.matrix().left.reduce(0, +), sums.incomeCents + sums.expenseCents)
        if let out = ProcessInfo.processInfo.environment["GIROCRAB_XLSX_OUT"] {
            try MonthWorkbook.file(data, palette: BookPalette(data)).data().write(to: URL(fileURLWithPath: out + "/\(name).xlsx"))
            let matrix = data.matrix()
            let rows = matrix.rows.flatMap { [$0] + $0.children.flatMap { [$0] + $0.children } }
            try PDFPage.data(of: MonthPrintPage(matrix: matrix, rows: rows, person: nil, palette: BookPalette(data)), size: MonthPrintPage.size)?.write(to: URL(fileURLWithPath: out + "/\(name)-druck.pdf"))
            let figures = BookFigures(data.counting([.giro]), palette: BookPalette(data))
            try PDFPage.data(of: ChartsPrintPage(tiles: ChartKind.standard, figures: figures), size: ChartsPrintPage.size)?.write(to: URL(fileURLWithPath: out + "/\(name)-diagramme.pdf"))
            let merchant = try XCTUnwrap(data.merchants.first { $0.key.hasPrefix("amazon") } ?? data.merchants.first)
            try PDFPage.data(of: MerchantPrintPage(merchant: merchant, data: data), size: MerchantPrintPage.size)?.write(to: URL(fileURLWithPath: out + "/\(name)-haendler.pdf"))
            #if os(macOS)
            func picture(_ view: some View, _ file: String) throws {
                let host = NSHostingView(rootView: AnyView(view.environment(model).background(Color.white)))
                host.appearance = NSAppearance(named: .aqua)
                host.frame = CGRect(origin: .zero, size: host.fittingSize)
                let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
                window.contentView = host
                host.layoutSubtreeIfNeeded()
                let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: rep)
                try rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: out + "/\(name)-\(file).png"))
            }
            let checks = data.accountChecks([.giro], person: nil), book = BookCheck(checks, left: data.counting([.giro]).matrix().left)
            try picture(CheckDetails(year: year, month: 6, checks: checks, state: book.state[6], difference: book.difference[6], changed: {}, close: {}), "abgleich")
            try picture(SharedAccountsForm(data: data, shared: .init(accounts: Set(data.accounts.keys.sorted().prefix(1)))) { _ in }, "gemeinsam")
            try picture(BoardCustomizer(raw: .constant(""), standard: ChartKind.standard, title: "Was möchtest du sehen?", done: {}) { EmptyView() }, "anpassen")
            #endif
        }
    }
}
