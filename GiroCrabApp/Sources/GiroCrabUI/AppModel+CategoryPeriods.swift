import Foundation
import GiroCrabCore

/// „Zeiträume der Unterkategorien“ (#425): a main category whose sidebar sum, list, tiles and chart
/// take every subcategory in its own period. Saved per category, like the period itself.
extension AppModel {
    static let subcategoryPeriodsKey = "period.subcategoryPeriods"

    /// Categories whose switch is off although a subcategory has another period.
    static let singlePeriodKey = "period.singlePeriodCategories"

    private func storedIDs(_ key: String) -> Set<Int64> {
        Set((AppDefaults.store.stringArray(forKey: key) ?? []).compactMap { Int64($0) })
    }

    private func store(_ ids: Set<Int64>, _ key: String) {
        AppDefaults.store.set(ids.sorted().map { String($0) }, forKey: key)
    }

    /// Categories that take each subcategory in its own period: by themselves as soon as a subcategory is
    /// set to another period, or by the switch; never when the switch was turned off.
    var mixedCategoryIDs: Set<Int64> {
        categoriesWithDifferingPeriods.union(storedIDs(Self.subcategoryPeriodsKey)).subtracting(storedIDs(Self.singlePeriodKey))
    }

    /// Main categories with a subcategory, at any depth, set to another period than theirs. Pinned
    /// categories count by their own filters and stay out.
    private var categoriesWithDifferingPeriods: Set<Int64> {
        let saved = savedCategoryPeriods
        guard !saved.isEmpty else { return [] }
        let periods = sidebarPeriods(saved: saved)
        var out: Set<Int64> = []
        // children first, so a difference further down reaches every category above it
        for c in categories.reversed() {
            guard let parent = c.parentId else { continue }
            if out.contains(c.id) || periods[c.id] != periods[parent] { out.insert(parent) }
        }
        return out.filter { governingKey(for: "c\($0)") == nil }
    }

    func usesSubcategoryPeriods(_ id: Int64) -> Bool { mixedCategoryIDs.contains(id) }

    func setUsesSubcategoryPeriods(_ on: Bool, for id: Int64) {
        var (chosen, single) = (storedIDs(Self.subcategoryPeriodsKey), storedIDs(Self.singlePeriodKey))
        if on { chosen.insert(id); single.remove(id) } else { chosen.remove(id); single.insert(id) }
        store(chosen, Self.subcategoryPeriodsKey)
        store(single, Self.singlePeriodKey)
        subcategoryPeriodsRevision &+= 1
        refreshOwnPeriodSums()
    }

    /// The period a category's sidebar sum covers: the pin's (its own or a main category's), else `sidebarPeriods`.
    func sidebarPeriod(of id: Int64) -> Period {
        if sumsFollowAccountFilter { return requestedPeriod.period }
        if let key = governingKey(for: "c\(id)") { return filterSet(forKey: key).period }
        return sidebarPeriods(saved: savedCategoryPeriods)[id] ?? Self.categoryDefaultPeriod
    }

    /// The category has a period of its own that can be removed; a pinned one keeps its filters' period (#1469).
    func hasOwnPeriod(_ id: Int64) -> Bool {
        governingKey(for: "c\(id)") == nil && savedCategoryPeriods[String(id)] != nil
    }

    /// Sets a category's period from the sidebar, whatever is open; `nil` removes its own one.
    func choosePeriod(_ period: Period?, for id: Int64) {
        if let key = governingKey(for: "c\(id)") {
            guard let period else { return }
            if Self.categoryFilterKey(sidebarSelection).flatMap(governingKey) == key {
                interactivePeriod = period // the open list shows these filters and saves them
            } else {
                setPinnedPeriod(period, forKey: key)
            }
            return
        }
        // with „V“ a chosen period counts for everything below it: the switch goes on by itself
        if period != nil, categoryPeriodTags[id] == .different { setForcesPeriodOnSubcategories(true, for: id) }
        if let period { setCategoryPeriod(period, for: id) } else { removeCategoryPeriods([id]) }
        showCategoryPeriodsInList()
    }

    // MARK: one period for all subcategories

    func hasSubcategories(_ id: Int64) -> Bool { categories.contains { $0.parentId == id } }

    /// The window's switch: every subcategory counts in this category's period. Their own periods stay
    /// saved and count again when it is off.
    func forcesPeriodOnSubcategories(_ id: Int64) -> Bool {
        _ = subcategoryPeriodsRevision
        return storedIDs(Self.singlePeriodKey).contains(id)
    }

    func setForcesPeriodOnSubcategories(_ on: Bool, for id: Int64) {
        var ids = storedIDs(Self.singlePeriodKey)
        if on { ids.insert(id) } else { ids.remove(id) }
        store(ids, Self.singlePeriodKey)
        subcategoryPeriodsRevision &+= 1
        refreshOwnPeriodSums()
        showCategoryPeriodsInList()
    }

    // MARK: opening balance

    static let openingBalanceKey = "period.openingBalanceCategories"

    /// Only for income: the balance at the start of the period is money that was already there.
    func offersOpeningBalance(_ c: GiroCrabCore.Category) -> Bool {
        let role = c.role ?? c.inheritedRole
        return role == .income || role == .salary || c.name.localizedCaseInsensitiveContains(String(localized: "Einnahmen"))
    }

    /// The accounts an opening balance adds up: those whose balance follows from their bookings. A depot or
    /// a tangible asset (both `.brokerage`) gains and loses value without one, so the sum would never meet the balance.
    var openingBalanceAccounts: [Account] {
        allAccounts.filter { $0.inHistory && $0.currency == "EUR" && Self.followsBookings($0.kind) }
    }

    static func followsBookings(_ kind: AccountKind) -> Bool {
        switch kind {
        case .brokerage, .order, .loan: false
        default: true
        }
    }

    func countsOpeningBalance(_ id: Int64) -> Bool {
        _ = subcategoryPeriodsRevision
        return storedIDs(Self.openingBalanceKey).contains(id)
    }

    func setCountsOpeningBalance(_ on: Bool, for id: Int64) {
        var ids = storedIDs(Self.openingBalanceKey)
        if on { ids.insert(id) } else { ids.remove(id) }
        store(ids, Self.openingBalanceKey)
        subcategoryPeriodsRevision &+= 1
        refreshOwnPeriodSums()
    }

    /// The open category list follows a period chosen in the sidebar.
    private func showCategoryPeriodsInList() {
        guard case .category? = sidebarSelection, let next = ownCategoryPeriod(for: sidebarSelection) else { return }
        loadsSelectionInBackground = true
        defer { loadsSelectionInBackground = false }
        if next != period { period = next } else { periodDidChange() }
    }

    /// The small sign behind each category's sum: M, Q, J, G … or V for different periods below it.
    func makeCategoryPeriodTags() -> [Int64: CategoryPeriodTag] {
        let periods = sidebarPeriods(saved: savedCategoryPeriods)
        let differing = categoriesWithDifferingPeriods, mixed = mixedCategoryIDs
        let shown = { (id: Int64) -> Period in
            if self.sumsFollowAccountFilter { return self.requestedPeriod.period } // as `sidebarPeriod(of:)`, one tree walk for all
            // a pinned category (or one below it) counts in the period of the pin
            if let key = self.governingKey(for: "c\(id)") { return self.filterSet(forKey: key).period }
            return periods[id] ?? Self.categoryDefaultPeriod
        }
        var out: [Int64: CategoryPeriodTag] = [:]
        for c in categories {
            let varied = !sumsFollowAccountFilter && differing.contains(c.id) && mixed.contains(c.id)
            out[c.id] = varied ? .different : .period(shown(c.id))
        }
        return out
    }

    /// The selected category has subcategories, so the filter menu offers the switch.
    var offersSubcategoryPeriods: Bool {
        guard case .category(let id)? = shownSelection else { return false }
        return categories.contains { $0.parentId == id }
    }

    /// The filter menu's switch for the selected category; the list, tiles, chart and sidebar sums
    /// follow in the background.
    var interactiveUsesSubcategoryPeriods: Bool {
        get {
            _ = subcategoryPeriodsRevision // redraws the switch
            guard case .category(let id)? = sidebarSelection else { return false }
            return usesSubcategoryPeriods(id)
        }
        set {
            guard case .category(let id)? = sidebarSelection, newValue != usesSubcategoryPeriods(id) else { return }
            setUsesSubcategoryPeriods(newValue, for: id)
            listLimit = Self.defaultListLimit
            loadsFilterInBackground = true
            defer { loadsFilterInBackground = false }
            reloadAfterFilterChange()
        }
    }

    /// The shown category takes its subcategories' periods: the header names that instead of one period.
    var showsSubcategoryPeriods: Bool {
        _ = subcategoryPeriodsRevision
        guard includeSubcategories, case .category(let id)? = shownSelection else { return false }
        return usesSubcategoryPeriods(id)
    }

    /// Each category's period in the sidebar: its own one, else its main category's, else the whole time: the
    /// period above the bookings belongs to the bookings alone. `categories` come in tree order.
    static let categoryDefaultPeriod = Period.all

    func sidebarPeriods(saved: [String: String]) -> [Int64: Period] {
        var out: [Int64: Period] = [:]
        let single = storedIDs(Self.singlePeriodKey)
        var forced: Set<Int64> = []
        for c in categories {
            if let parent = c.parentId, single.contains(parent) || forced.contains(parent), let period = out[parent] {
                forced.insert(c.id)
                out[c.id] = period
                continue
            }
            out[c.id] = saved[String(c.id)].flatMap { Period(storageKey: $0) } ?? c.parentId.flatMap { out[$0] } ?? Self.categoryDefaultPeriod
        }
        return out
    }

    /// ISO start/end of `period` with the custom dates and the pay cycle of the selection.
    func dateRange(of period: Period) -> (String?, String?) {
        // a category view keeps the general custom range with the account views' filters
        if period == .custom, showsCategoryView, let from = parkedAccountFilters.customFrom, let to = parkedAccountFilters.customTo {
            return PeriodSetting(.custom, customFrom: from, customTo: to).range(salaryCycle: salaryCycle)
        }
        return PeriodSetting(period, customFrom: customPeriodFrom, customTo: customPeriodTo).range(salaryCycle: salaryCycle)
    }

    /// `BookingFilter.categoryRanges` of the category `id` shown in `range`: itself in `range`, each
    /// subcategory in its own period (or the one above it); a subcategory that does not take its own
    /// subcategories' periods covers them in its period. Empty when the category does not use them.
    func categoryRanges(for id: Int64, in range: (String?, String?)) -> [CategoryRange] {
        guard includeSubcategories, usesSubcategoryPeriods(id) else { return [] }
        let saved = savedCategoryPeriods, mixed = mixedCategoryIDs
        var children: [Int64: [Int64]] = [:]
        for c in categories { if let p = c.parentId { children[p, default: []].append(c.id) } }
        var out: [CategoryRange] = []
        func walk(_ id: Int64, _ r: (String?, String?), ownPeriods: Bool) {
            out.append(CategoryRange(categoryId: id, dateFrom: r.0, dateTo: r.1))
            for k in children[id] ?? [] {
                let own = ownPeriods ? saved[String(k)].flatMap { Period(storageKey: $0) }.map(dateRange(of:)) : nil
                walk(k, own ?? r, ownPeriods: ownPeriods && mixed.contains(k))
            }
        }
        walk(id, range, ownPeriods: true)
        return out
    }
}

/// Sign of a category's period in the sidebar: one letter, the name is in the tooltip.
enum CategoryPeriodTag: Equatable {
    case period(Period)
    /// The subcategories have different periods; the sum adds each in its own.
    case different

    var letter: String {
        switch self {
        case .different: String(localized: "V")
        case .period(let period):
            switch period {
            case .all: String(localized: "G")
            case .year, .months12: String(localized: "J")
            case .quarter: String(localized: "Q")
            case .month, .sinceSalary, .days(30): String(localized: "M")
            case .days: String(localized: "T")
            case .custom: String(localized: "E")
            }
        }
    }

    var help: String {
        switch self {
        case .different: String(localized: "Verschiedene Zeiträume: Jede Unterkategorie zählt in ihrem eigenen Zeitraum.")
        case .period(let period): String(localized: "Zeitraum: \(period.title)")
        }
    }
}
