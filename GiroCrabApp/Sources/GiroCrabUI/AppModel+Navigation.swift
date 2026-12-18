import Foundation

extension AppModel {
    /// The view the main window shows now; nil without a sidebar selection (iPhone: the sidebar itself).
    var viewLocation: ViewLocation? {
        guard let item = sidebarSelection else { return nil }
        var location = ViewLocation(item: item)
        if case .account(let id) = item, depotKind(of: id) == .securities { location.depotTab = depotTab }
        if item == .wealth {
            location.wealthScope = wealthScope
            location.wealthDistributions = wealthScope == .securities && wealthShowsDistributions
        }
        location.page = mainPage
        location.scope = scope
        return location
    }

    /// Called when the sidebar selection or a view tab changed.
    func noteNavigation() {
        guard !isNavigatingHistory, let location = viewLocation else { return }
        navigationHistory.visit(location)
    }

    /// Another vault (unlock, lock, demo): nothing visited before belongs to it.
    func resetNavigationHistory() {
        navigationHistory = NavigationHistory(current: viewLocation)
    }

    /// Whether the account, group or category of a visited view is still there.
    private func exists(_ location: ViewLocation) -> Bool {
        switch location.item {
        case .account(let id): account(for: id) != nil
        case .category(let id): categoryTree.node(id) != nil
        case .group(let id): !(groups.first { $0.id == id }?.accounts.isEmpty ?? true)
        case .bank(let key): bankGroup(for: key) != nil
        case .userGroup(let uuid): userGroups.contains { $0.uuid == uuid }
        case .allAccounts, .uncategorized, .documents, .receipts, .newBookings, .planned, .directDebits, .subscriptions, .wealth: true
        }
    }

    var canGoBack: Bool { isUnlocked && navigationHistory.canMove(back: true, where: exists) }
    var canGoForward: Bool { isUnlocked && navigationHistory.canMove(back: false, where: exists) }

    func goBack() { showHistory(back: true) }
    func goForward() { showHistory(back: false) }

    private func showHistory(back: Bool) {
        guard isUnlocked, let target = navigationHistory.move(back: back, where: exists) else { return }
        isNavigatingHistory = true
        defer { isNavigatingHistory = false }
        if let tab = target.depotTab { depotTab = tab }
        if let scope = target.wealthScope {
            wealthScope = scope
            wealthShowsDistributions = target.wealthDistributions
        }
        if sidebarSelection != target.item { selectFromSidebar(target.item) }
        if scope != target.scope { scope = target.scope }
        if mainPage != target.page { mainPage = target.page }
    }

    /// Several changes as one step of the history.
    func asOneStep(_ change: () -> Void) {
        let outer = isNavigatingHistory
        isNavigatingHistory = true
        change()
        isNavigatingHistory = outer
        noteNavigation()
    }

    /// The column shows a header that „Kopfbereich minimieren“ folds to one line: the booking list's
    /// and a depot's or Sachwerte account's, except the depot's „Ausschüttungen“ tab.
    var hasMinimizableHeader: Bool {
        guard isUnlocked, mainColumn == .bookings, mainPage == .list else { return false }
        switch presentation {
        case .bookings: return demoActive || !allAccounts.isEmpty
        case .securities: return depotTab != .distributions
        case .tangible: return true
        }
    }
}

extension AppModel {
    /// The start page „Übersicht“: across all accounts, nothing selected in the sidebar's lists.
    func showHome() {
        asOneStep {
            if sidebarSelection != .allAccounts { sidebarSelection = .allAccounts }
            scope = .all
            mainPage = .home
        }
    }

    /// Contracts (Abos & Verträge) for pages that list them outside their own view.
    func ensureSubscriptionsLoaded() {
        // one setting read: cheap, and it picks up contracts written since the last read
        if recurring.isEmpty { refreshRecurring() } else { loadSubscriptionData() }
        seedDemoSubscriptions()  // demo vault only, as when „Abos & Verträge“ opens
    }

    /// The emergency folder, a page of its own (opened from the sidebar and the start page tile).
    func showEmergencyFolder() {
        asOneStep {
            if sidebarSelection != .allAccounts { sidebarSelection = .allAccounts }
            mainPage = .emergency
        }
    }

    /// The account chosen last, for „Beim Start zeigen: Zuletzt gewähltes Konto“.
    static let lastAccountKey = "home.lastAccount"

    func noteLastAccount() {
        guard launchPageApplied, holdsRealData else { return }
        switch sidebarSelection {
        case .account(let id): AppDefaults.store.set(NSNumber(value: id), forKey: Self.lastAccountKey)
        case .allAccounts: AppDefaults.store.removeObject(forKey: Self.lastAccountKey)
        default: break
        }
    }

    /// Once per launch: open on the start page unless switched off (`home.atLaunch`) or a start
    /// view was asked for.
    func applyLaunchPage() {
        guard !launchPageApplied, !Self.runningUnitTests else { return }
        launchPageApplied = true
        guard options.initialView == "alle", options.screenshotPath == nil, options.demoSheetName == nil, options.demoSettings == nil, mainPage == .list, sidebarSelection == .allAccounts else { return }
        if AppDefaults.store.object(forKey: HomeLayoutStore.atLaunchKey) as? Bool ?? true {
            mainPage = .home
        } else if holdsRealData, let id = AppDefaults.store.object(forKey: Self.lastAccountKey) as? NSNumber, account(for: id.int64Value) != nil {
            sidebarSelection = .account(id.int64Value)
        }
        resetNavigationHistory()
    }
}
