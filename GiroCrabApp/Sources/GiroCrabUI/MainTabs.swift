#if os(macOS)
import SwiftUI
import GiroCrabCore

/// Where the main column lies in the window, for `CenteredTabs`.
@MainActor @Observable
final class ToolbarCentering {
    static let shared = ToolbarCentering()
    /// Width of the sidebar and of the whole window.
    var sidebar: CGFloat = 0
    var window: CGFloat = 0
    /// Room for ‹ › and the buttons at the right end.
    static let edges: CGFloat = 284

    /// Empty space behind (positive) or before (negative) the tabs: the toolbar centres its item in the main
    /// column, the tabs belong in the middle of the window. Less in a narrow one, so no button is pushed out.
    static func padding(sidebar: CGFloat, window: CGFloat, tabs: CGFloat, control: CGFloat) -> CGFloat {
        let wanted = sidebar - control
        let free = max(0, window - sidebar - edges - tabs - control)
        return min(max(wanted, -free), free)
    }
}

/// The tabs in the middle of the window; behind them what the open page can show differently (`control`).
struct CenteredTabs<Control: View>: View {
    @ViewBuilder let control: Control
    @State private var tabs: CGFloat = 0
    @State private var extra: CGFloat = 0

    var body: some View {
        let place = ToolbarCentering.shared
        let padding = ToolbarCentering.padding(sidebar: place.sidebar, window: place.window, tabs: tabs, control: extra)
        HStack(spacing: 0) {
            MainTabs().onGeometryChange(for: CGFloat.self) { $0.size.width } action: { tabs = $0 }
            control.padding(.leading, 8).fixedSize()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { extra = $0 }
        }
        .padding(.trailing, max(padding, 0))
        .padding(.leading, max(-padding, 0))
    }
}

/// The tabs in the middle of the Mac toolbar: Übersicht, Alle Umsätze ⌄, Sparpläne, Auswertung ⌄, Steuer.
/// Resting on a tab with ⌄ opens its window below it, the texts of both in one line; the tab then carries the
/// chosen name. Widths are fixed, so nothing moves. Design page: `docs/SYMBOLLEISTE_UI.md`.
struct MainTabs: View {
    @Environment(AppModel.self) private var model
    @State private var showsBookings = false
    @State private var showsAnalysis = false

    /// `nil`: a page without a tab (Belege, Geplant, a depot …).
    private var current: TopTab? {
        if model.mainColumn == .wealth { return .analysis }
        guard model.mainColumn == .bookings, model.presentation == .bookings else { return nil }
        return TopTab(page: model.mainPage, scope: model.scope)
    }

    private var showsNew: Bool { model.sidebarRowSelection(for: .newBookings).isSelected }

    var body: some View {
        HStack(spacing: 2) {
            tab(.home)
            tab(.bookings, name: showsNew ? String(localized: "Neue Umsätze") : model.directionFilter.segmentTitle,
                names: BookingDirection.ordered.map(\.segmentTitle) + [String(localized: "Neue Umsätze")],
                isSet: !showsNew && model.directionFilter != .all, isNew: model.newCount > 0, window: $showsBookings)
                .dwellPopover(isPresented: $showsBookings, textInset: Self.inset) { bookingsWindow }
            tab(.savings)
            tab(.analysis, name: model.mainColumn == .wealth ? String(localized: "Vermögen") : TopTab.analysis.title,
                names: [TopTab.analysis.title, String(localized: "Vermögen")], window: $showsAnalysis)
                .dwellPopover(isPresented: $showsAnalysis, textInset: Self.inset) { analysisWindow }
            tab(.tax)
        }
        .padding(2)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Ansicht")
    }

    private static let inset: CGFloat = 12

    private func tab(_ tab: TopTab, name: String? = nil, names: [String] = [], isSet: Bool = false, isNew: Bool = false,
                     window: Binding<Bool>? = nil) -> some View {
        let chosen = current == tab
        return Button {
            if chosen, let window { window.wrappedValue = true } else { model.open(tab) }
        } label: {
            HStack(spacing: 5) {
                ZStack(alignment: .leading) {
                    // the widest name keeps the place, so the other tabs stay where they are
                    ForEach(names.isEmpty ? [tab.title] : names, id: \.self) { Text($0).fontWeight(.semibold).hidden() }
                    Text(name ?? tab.title)
                        .fontWeight(chosen ? .semibold : .regular)
                        .foregroundStyle(isSet ? Theme.signal : chosen ? Theme.text : Theme.secondary)
                        .overlay(alignment: .topTrailing) {
                            if isNew { Circle().fill(Theme.newDot).frame(width: 6, height: 6).offset(x: 8, y: -1) }
                        }
                }
                if window != nil {
                    Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(Theme.secondary).padding(.leading, 4)
                }
            }
            .fixedSize()
            .padding(.horizontal, Self.inset).frame(height: 24)
            .background(Capsule().fill(chosen ? Theme.selection : .clear))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isNew ? Text("\(name ?? tab.title), \(model.newCount) neue Buchungen") : Text(name ?? tab.title))
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private var bookingsWindow: some View {
        VStack(spacing: 0) {
            row(.all)
            DwellRow(title: Text("Neue Umsätze"), chosen: showsNew, note: model.newCount > 0 ? "\(model.newCount)" : nil, isNew: model.newCount > 0) {
                model.mainPage = .list
                model.selectFromSidebar(.newBookings)
                showsBookings = false
            }
            row(.income)
            row(.expense)
        }
        .padding(DwellWindow.padding)
        .frame(width: DwellWindow.width)
    }

    private func row(_ direction: BookingDirection) -> some View {
        DwellRow(title: Text(direction.segmentTitle), chosen: current == .bookings && !showsNew && model.directionFilter == direction) {
            model.open(.bookings)
            model.interactiveDirectionFilter = direction
            showsBookings = false
        }
    }

    private var analysisWindow: some View {
        VStack(spacing: 0) {
            DwellRow(title: Text(TopTab.analysis.title), chosen: model.mainColumn != .wealth && current == .analysis) {
                model.open(.analysis)
                showsAnalysis = false
            }
            DwellRow(title: Text("Vermögen"), chosen: model.mainColumn == .wealth) {
                model.selectFromSidebar(.wealth)
                showsAnalysis = false
            }
        }
        .padding(DwellWindow.padding)
        .frame(width: DwellWindow.width)
    }
}

extension AppModel {
    /// Opens a tab from any page. What has no tab of its own (Belege, Vermögen, „Neue Umsätze“) ends there.
    func open(_ tab: TopTab) {
        asOneStep {
            if mainColumn != .bookings || presentation != .bookings || sidebarSelection == .newBookings {
                selectFromSidebar(.allAccounts)
            }
            tab.apply(to: self)
        }
    }

    /// Accounts „Abrufen“ can fetch one by one.
    var singlySyncableAccounts: [Account] {
        allAccounts.filter { account in
            guard !account.isArchived, !account.accessRevoked,
                  let connection = connections.first(where: { $0.id == account.connectionId }) else { return false }
            return supportsAccountSync(connection) && bankingGate(for: connection) == nil
        }
    }
}

/// „Abrufen ⌄“: a click on the symbol fetches every account; resting on it or a click on ⌄ offers each one.
struct SyncToolbarButton: View {
    @Environment(AppModel.self) private var model
    @State private var showsAccounts = false

    var body: some View {
        HStack(spacing: 0) {
            Button { showsAccounts = false; model.requestSyncAll() } label: {
                Label("Abrufen", systemImage: "arrow.triangle.2.circlepath").labelStyle(.iconOnly)
            }
            .accessibilityHint("Ruft alle Konten ab")
            // its own button: a click on the sign opens the window instead of fetching everything
            Button { showsAccounts.toggle() } label: {
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(Theme.secondary)
                    .frame(width: 14, height: 24).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Konten")
        }
        .disabled(model.bankingBlocksAll)
        .dwellPopover(isPresented: $showsAccounts, enabled: !model.bankingBlocksAll) { window }
    }

    private var window: some View {
        let accounts = model.singlySyncableAccounts
        return ScrollView {
            VStack(spacing: 0) {
                DwellRow(title: Text("Alle Konten")) { showsAccounts = false; model.requestSyncAll() }
                if !accounts.isEmpty { Divider().padding(.vertical, 3) }
                ForEach(accounts) { account in
                    DwellRow(title: Text(account.name), redaction: .personal) {
                        showsAccounts = false
                        model.requestSyncAccount(account)
                    }
                }
            }
            .padding(DwellWindow.padding)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: 250)
        .frame(maxHeight: 420)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// „•••“ at the end of the toolbar: what is rarely needed.
struct MoreToolbarMenu: View {
    @Environment(AppModel.self) private var model
    @AppStorage(ViewLayout.inspectorKey) private var showInspector = true

    var body: some View {
        Menu {
            Button("Suchen …", systemImage: "magnifyingglass") { ToolbarSearch.focus() }
            Button(showInspector ? "Infobereich ausblenden" : "Infobereich einblenden", systemImage: "sidebar.trailing") { showInspector.toggle() }
            Button("Drucken …", systemImage: "printer") { model.showPrintSheet = true }
            Divider()
            Button("Symbolleiste anpassen …", systemImage: "slider.horizontal.3") { ToolbarLayoutStore.shared.isCustomizing = true }
            SettingsLink { Label("Einstellungen …", systemImage: "gearshape") }
        } label: { Label("Mehr", systemImage: "ellipsis") }
            .menuIndicator(.hidden)
            .help("Mehr")
    }
}
#endif
