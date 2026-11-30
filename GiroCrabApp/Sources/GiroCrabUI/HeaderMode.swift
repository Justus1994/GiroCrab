import SwiftUI

/// „Kopfbereich“ in one choice instead of separate switches (Einstellungen › Allgemein, Menü Ansicht):
/// it sets „Kopfbereich minimieren“, „Auswertungen anzeigen“ and „Diagramm anzeigen“ together.
/// The diagram switch stays on its own in the Ansicht menu.
enum HeaderMode: String, CaseIterable, Identifiable {
    case full, compact, off
    var id: String { rawValue }

    var title: String {
        switch self {
        case .full: String(localized: "Voll")
        case .compact: String(localized: "Kompakt")
        case .off: String(localized: "Aus")
        }
    }

    /// The mode the three stored switches stand for (a mix the user set by hand counts as the nearest).
    static func of(compact: Bool, statistics: Bool, chartCollapsed: Bool) -> HeaderMode {
        if !statistics && chartCollapsed { return .off }
        return compact ? .compact : .full
    }

    /// compactHeader, showStatistics, headerChartCollapsed
    var switches: (compact: Bool, statistics: Bool, chartCollapsed: Bool) {
        switch self {
        case .full: (false, true, false)
        case .compact: (true, true, false)
        case .off: (true, false, true)
        }
    }
}

/// The picker for both places.
struct HeaderModePicker: View {
    @AppStorage(ViewLayout.compactHeaderKey) private var compactHeader = false
    @AppStorage(ViewLayout.statisticsKey) private var showStatistics = true
    @AppStorage(ViewLayout.headerChartCollapsedKey) private var chartCollapsed = false

    var body: some View {
        Picker("Kopfbereich", selection: Binding(
            get: { HeaderMode.of(compact: compactHeader, statistics: showStatistics, chartCollapsed: chartCollapsed) },
            set: { mode in
                let s = mode.switches
                compactHeader = s.compact
                showStatistics = s.statistics
                chartCollapsed = s.chartCollapsed
            }
        )) {
            ForEach(HeaderMode.allCases) { Text($0.title).tag($0) }
        }
    }
}

/// One density for the booking list and the sidebar; the sidebar can still be set on its own.
struct DensityPicker: View {
    @AppStorage(BookingDensity.defaultsKey) private var bookingDensity: BookingDensity = .standard
    @AppStorage(SidebarDensity.defaultsKey) private var sidebarDensity: SidebarDensity = .defaultValue

    var body: some View {
        Picker("Dichte", selection: Binding(get: { bookingDensity }, set: { d in
            bookingDensity = d
            sidebarDensity = d == .compact ? .compact : .spacious
        })) {
            ForEach(BookingDensity.allCases) { Text($0.title).appFont(.body).tag($0) }
        }
    }
}
