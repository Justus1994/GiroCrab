import SwiftUI

/// The top tabs on iPhone and iPad (the Mac has them in the toolbar, `BookingScopePicker`):
/// a segmented control where there is room, a row of buttons to swipe through on a phone.
struct TopTabBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var selection: Binding<TopTab> {
        Binding(get: { TopTab(page: model.mainPage, scope: model.scope) }, set: { $0.apply(to: model) })
    }

    /// iPhone: Übersicht, Buchungen, Sparpläne – analysis and tax stay on iPad and Mac.
    private var tabs: [TopTab] { sizeClass == .compact ? [.home, .bookings, .savings] : TopTab.allCases }

    var body: some View {
        Picker("Ansicht", selection: selection) {
            ForEach(tabs) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .padding(.horizontal, sizeClass == .compact ? 16 : 20)
        .padding(.vertical, 8)
        // a phone never stays on a page it has no tab for (e.g. after the window got narrower)
        .onChange(of: sizeClass, initial: true) { _, size in
            if size == .compact, model.mainPage == .analysis || model.mainPage == .tax { model.mainPage = .list }
        }
    }
}
