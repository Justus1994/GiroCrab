import Foundation
import GiroCrabCore

/// „Zeiträume der Unterkategorien“ (#425): a main category whose sidebar sum, list, tiles and chart
/// take every subcategory in its own period. Saved per category, like the period itself.
extension AppModel {
    static let subcategoryPeriodsKey = "period.subcategoryPeriods"

    /// Categories that take each subcategory in its own period.
    var mixedCategoryIDs: Set<Int64> {
        Set((AppDefaults.store.stringArray(forKey: Self.subcategoryPeriodsKey) ?? []).compactMap { Int64($0) })
    }

    func usesSubcategoryPeriods(_ id: Int64) -> Bool { mixedCategoryIDs.contains(id) }

    func setUsesSubcategoryPeriods(_ on: Bool, for id: Int64) {
        var ids = mixedCategoryIDs
        if on { ids.insert(id) } else { ids.remove(id) }
        AppDefaults.store.set(ids.sorted().map { String($0) }, forKey: Self.subcategoryPeriodsKey)
        subcategoryPeriodsRevision &+= 1
        refreshOwnPeriodSums()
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

    /// Each category's period in the sidebar: its own one, else its main category's when that takes
    /// the periods of its subcategories, else the general one. `categories` come in tree order.
    func sidebarPeriods(saved: [String: String], mixed: Set<Int64>) -> [Int64: Period] {
        var out: [Int64: Period] = [:]
        for c in categories {
            let inherited = c.parentId.flatMap { mixed.contains($0) ? out[$0] : nil } ?? generalPeriod
            out[c.id] = saved[String(c.id)].flatMap { Period(storageKey: $0) } ?? inherited
        }
        return out
    }

    /// ISO start/end of `period` with the custom dates and the pay cycle of the selection.
    func dateRange(of period: Period) -> (String?, String?) {
        PeriodSetting(period, customFrom: customPeriodFrom, customTo: customPeriodTo).range(salaryCycle: salaryCycle)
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
