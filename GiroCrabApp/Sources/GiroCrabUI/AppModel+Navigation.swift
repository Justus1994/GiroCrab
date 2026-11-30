import Foundation
import GiroCrabCore

extension AppModel {
    private static let historyLimit = 50

    private var here: NavigationPoint { NavigationPoint(selection: sidebarSelection, page: mainPage, scope: scope) }

    func recordNavigation(selection: SidebarItem?) {
        push(NavigationPoint(selection: selection, page: mainPage, scope: scope))
    }

    func recordNavigation(page old: MainPage) {
        push(NavigationPoint(selection: sidebarSelection, page: old, scope: scope))
    }

    private func push(_ point: NavigationPoint) {
        guard backHistory.last != point else { return }
        backHistory.append(point)
        if backHistory.count > Self.historyLimit { backHistory.removeFirst() }
        forwardHistory.removeAll()
    }

    var canGoBack: Bool { !backHistory.isEmpty }
    var canGoForward: Bool { !forwardHistory.isEmpty }

    func goBack() {
        guard let target = backHistory.popLast() else { return }
        forwardHistory.append(here)
        apply(target)
    }

    func goForward() {
        guard let target = forwardHistory.popLast() else { return }
        backHistory.append(here)
        apply(target)
    }

    private func apply(_ point: NavigationPoint) {
        navigatingHistory = true
        defer { navigatingHistory = false }
        if scope != point.scope { scope = point.scope }
        if mainPage != point.page { mainPage = point.page }
        if sidebarSelection != point.selection { sidebarSelection = point.selection }
    }
}

extension AppModel {
    /// The start page „Übersicht“: across all accounts, nothing selected in the sidebar's lists.
    func showHome() {
        if sidebarSelection != .allAccounts { sidebarSelection = .allAccounts }
        scope = .all
        mainPage = .home
    }

    /// Contracts (Abos & Verträge) for pages that list them outside their own view.
    func ensureSubscriptionsLoaded() {
        // one setting read: cheap, and it picks up contracts written since the last read
        if recurring.isEmpty { refreshRecurring() } else { loadSubscriptionData() }
        seedDemoSubscriptions()  // demo vault only, as when „Abos & Verträge“ opens
    }

    /// The emergency folder, a page of its own (opened from the sidebar and the start page tile).
    func showEmergencyFolder() {
        if sidebarSelection != .allAccounts { sidebarSelection = .allAccounts }
        mainPage = .emergency
    }

    /// Once per launch: open on the start page unless switched off (`home.atLaunch`) or a start
    /// view was asked for.
    func applyLaunchPage() {
        guard !launchPageApplied, !Self.runningUnitTests else { return }
        launchPageApplied = true
        guard AppDefaults.store.object(forKey: HomeLayoutStore.atLaunchKey) as? Bool ?? true,
              options.initialView == "alle", options.screenshotPath == nil, options.demoSheetName == nil, options.demoSettings == nil, mainPage == .list, sidebarSelection == .allAccounts else { return }
        mainPage = .home
    }
}
