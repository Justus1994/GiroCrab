import Foundation
import GiroCrabCore

/// The pages of the booking column (top tabs).
enum MainPage: Equatable {
    case home, list, analysis, tax, emergency
}

/// One step of the back / forward history: what was selected in the sidebar and which page was open.
struct NavigationPoint: Equatable {
    let selection: SidebarItem?
    let page: MainPage
    let scope: BookingScope
}

/// The tabs at the top of the window.
enum TopTab: String, CaseIterable, Identifiable {
    case home, bookings, savings, analysis, tax
    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: String(localized: "Übersicht")
        case .bookings: String(localized: "Buchungen")
        case .savings: String(localized: "Sparpläne")
        case .analysis: String(localized: "Auswertung")
        case .tax: String(localized: "Steuer")
        }
    }

    init(page: MainPage, scope: BookingScope) {
        switch page {
        case .home, .emergency: self = .home
        case .analysis: self = .analysis
        case .tax: self = .tax
        case .list: self = scope == .investments ? .savings : .bookings
        }
    }

    @MainActor
    func apply(to model: AppModel) {
        switch self {
        case .home: model.showHome()
        // the scope through `selectScope`, like the toolbar picker: a chosen category ends there
        case .bookings: model.mainPage = .list; model.selectScope(.all)
        case .savings: model.mainPage = .list; model.selectScope(.investments)
        case .analysis: model.mainPage = .analysis
        case .tax: model.mainPage = .tax
        }
    }
}
