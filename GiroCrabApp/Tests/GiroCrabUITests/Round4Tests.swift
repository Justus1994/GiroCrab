import XCTest
@testable import GiroCrabUI
import GiroCrabCore

/// Emergency folder registers, tax overview steps, the movable categories block.
final class Round4Tests: XCTestCase {
    func testTaxStatus() {
        XCTAssertEqual(TaxStatus.of(found: [], reviewed: [], excluded: []), .empty)
        XCTAssertEqual(TaxStatus.of(found: [1, 2, 3], reviewed: [1], excluded: [2]), .review(1))
        XCTAssertEqual(TaxStatus.of(found: [1, 2], reviewed: [1], excluded: [2]), .done)
    }

    func testAllowanceHints() {
        XCTAssertTrue(TaxForm.n.allowanceHint(200_000)!.contains("lohnt"))
        XCTAssertNotNil(TaxForm.kap.allowanceHint(1_250))
        XCTAssertNil(TaxForm.household.allowanceHint(50_000))
        XCTAssertNil(TaxForm.n.allowanceHint(0))
    }

    func testEmergencyRegisterState() {
        let a = EmergencyEntry(id: "acc-1", register: .accounts, title: "Giro", detail: "", amount: "", custom: false)
        let b = EmergencyEntry(id: "acc-2", register: .accounts, title: "Tagesgeld", detail: "", amount: "", custom: false)
        var data = EmergencyData()
        XCTAssertEqual(EmergencyFolder.state(.accounts, entries: [a, b], data: data), .empty)
        data.entries["acc-1"] = EmergencyEntryInfo(note: "", action: nil, checked: true)
        XCTAssertEqual(EmergencyFolder.state(.accounts, entries: [a, b], data: data), .partial)
        data.entries["acc-2"] = EmergencyEntryInfo(note: "", action: .keep, checked: true)
        XCTAssertEqual(EmergencyFolder.state(.accounts, entries: [a, b], data: data), .done)
        // a register without entries is never done, a note makes it partial
        data.notes[EmergencyRegister.digital.rawValue] = "Passwort-Manager bei Anna"
        XCTAssertEqual(EmergencyFolder.state(.digital, entries: [], data: data), .partial)
    }

    func testEmergencyChangesAndPrint() {
        let now = [EmergencyEntry(id: "acc-1", register: .accounts, title: "Giro", detail: "DE…", amount: "1,00 €", custom: false),
                   EmergencyEntry(id: "sub-x", register: .contracts, title: "Strom", detail: "", amount: "", custom: false)]
        XCTAssertTrue(EmergencyFolder.changes(auto: now, last: [:]).added.isEmpty)  // before the first save
        let c = EmergencyFolder.changes(auto: now, last: ["acc-1": "Giro", "sub-old": "Streaming"])
        XCTAssertEqual(c.added, ["Strom"])
        XCTAssertEqual(c.removed, ["Streaming"])

        var data = EmergencyData()
        data.entries["sub-x"] = EmergencyEntryInfo(note: "auf Anna umschreiben", action: .keep, checked: true)
        data.custom = [EmergencyCustomEntry(register: .documents, title: "Testament")]
        data.notes[EmergencyRegister.documents.rawValue] = "Ordner im Arbeitszimmer"
        let sections = EmergencyFolder.printSections(auto: now, data: data)
        XCTAssertEqual(sections.map(\.title), ["2 Konten & Karten", "5 Verträge & Abos", "10 Wichtige Dokumente"])
        XCTAssertTrue(sections[1].rows[0].detail.contains("weiterlaufen lassen"))
        XCTAssertTrue(sections[1].rows[0].detail.contains("auf Anna umschreiben"))
        XCTAssertEqual(sections[2].rows.map(\.title), ["Testament", "Hinweis"])
        // stored and read back
        XCTAssertEqual(EmergencyData.decode(data.json), data)
        XCTAssertEqual(EmergencyData.decode(nil), EmergencyData())
    }

    func testInsuranceIsToldFromContracts() {
        XCTAssertTrue(EmergencyFolder.isInsurance("Haftpflichtversicherung"))
        XCTAssertTrue(EmergencyFolder.isInsurance("Kfz Autoversicherung"))
        XCTAssertFalse(EmergencyFolder.isInsurance("Fitnessstudio"))
    }

    func testSidebarBlockOrder() {
        XCTAssertEqual(SidebarBlock.order(""), [.payments, .accounts, .documents, .categories])
        // the earlier „Kategorien“ setting becomes the order once
        XCTAssertEqual(SidebarBlock.order("", legacyCategories: "beforeAccounts"), [.payments, .categories, .accounts, .documents])
        XCTAssertEqual(SidebarBlock.order("documents,documents,x", legacyCategories: "top"), [.documents, .payments, .accounts, .categories])
        let o = SidebarBlock.order("")
        XCTAssertEqual(SidebarBlock.move(.documents, before: .payments, in: o), [.documents, .payments, .accounts, .categories])
        XCTAssertEqual(SidebarBlock.move(.payments, before: .categories, in: o), [.accounts, .documents, .payments, .categories])
        XCTAssertEqual(SidebarBlock.shift(.payments, by: -1, in: o), o)
        XCTAssertEqual(SidebarBlock.shift(.categories, by: -1, in: o), [.payments, .accounts, .categories, .documents])
    }

    func testStreamCardsHideAndShow() {
        var raw = StreamCard.setHidden(.cashflow, true, in: "")
        XCTAssertEqual(StreamCard.hidden(raw), [.cashflow])
        raw = StreamCard.setHidden(.budgets, true, in: raw)
        XCTAssertEqual(raw, "cashflow,budgets")
        raw = StreamCard.setHidden(.cashflow, false, in: raw)
        XCTAssertEqual(StreamCard.hidden(raw), [.budgets])
        XCTAssertEqual(StreamCard.hidden("forecast"), [])
    }

    func testIPhoneOffersTheMostUsedCategoriesOfTheSameSide() {
        func cat(_ id: Int64, _ name: String, parent: Int64? = nil, count: UInt32, total: Int64,
                 role: CategoryRole = .consumption) -> GiroCrabCore.Category {
            GiroCrabCore.Category(id: id, parentId: parent, name: name, editName: name, sfSymbol: "tag", colorHex: "#000000", sortOrder: 0,
                                  depth: parent == nil ? 0 : 1, path: name, ownTotalCents: total, totalCents: total, transactionCount: count,
                                  budgetCents: nil, role: nil, effectiveRole: role)
        }
        let all = [cat(1, "Lebensmittel", count: 30, total: -50_000),           // has a child: not offered
                   cat(2, "Supermarkt", parent: 1, count: 25, total: -40_000),
                   cat(3, "Drogerie", count: 8, total: -5_000),
                   cat(4, "Freizeit", count: 12, total: -9_000),
                   cat(5, "Gehalt", count: 3, total: 300_000, role: .income),   // income: not for an expense
                   cat(7, "ETF-Sparpläne", count: 40, total: -60_000, role: .investment),  // saving, not spending
                   cat(6, "Leer", count: 0, total: 0)]                          // never used
        let offered = NewBookingsSwipe.frequentCategories(all, for: -1_500, excluding: 4)
        XCTAssertEqual(offered.map(\.name), ["Supermarkt", "Drogerie"])
        XCTAssertEqual(NewBookingsSwipe.frequentCategories(all, for: 2_000, excluding: nil).map(\.name), ["Gehalt"])
        XCTAssertEqual(NewBookingsSwipe.frequentCategories(all, for: -1, excluding: nil, limit: 1).map(\.name), ["Supermarkt"])
    }
}
