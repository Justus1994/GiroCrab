import SwiftUI
import GiroCrabCore

/// "REWE künftig immer als Supermarkt einordnen?" – asked right after a booking got a category by
/// hand, at the bottom of the booking column, so it is seen with or without the inspector
/// (docs/INSPEKTOR_UI.md). "Immer so" makes a plain merchant rule for the payee.
struct CategoryRulePrompt: Identifiable, Equatable {
    static let offKey = "categoryRulePrompt.off"
    let booking: Booking
    let categoryID: Int64
    let categoryName: String
    let payee: String
    var id: String { "\(booking.id)#\(categoryID)" }

    static func == (a: Self, b: Self) -> Bool { a.id == b.id }
}

struct CategoryRulePromptBar: View {
    @Environment(AppModel.self) private var model
    @State private var busy = false

    var body: some View {
        if let prompt = model.categoryRulePrompt {
            HStack(spacing: 12) {
                Image(systemName: "wand.and.stars").foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(prompt.payee) künftig immer als „\(prompt.categoryName)“ einordnen?")
                        .appFont(.callout, weight: .medium)
                        .sensitive([.personal, .labels])
                    Button("Nicht mehr fragen") {
                        AppDefaults.store.set(true, forKey: CategoryRulePrompt.offKey)
                        model.categoryRulePrompt = nil
                    }
                    .buttonStyle(.plain).appFont(.caption).foregroundStyle(Theme.secondary)
                }
                Spacer(minLength: 8)
                Button("Nur diese") { model.categoryRulePrompt = nil }
                Button("Immer so") {
                    busy = true
                    var booking = prompt.booking
                    booking.categoryId = prompt.categoryID
                    Task {
                        await model.setAlwaysCategorize(true, for: booking)
                        busy = false
                        model.categoryRulePrompt = nil
                    }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .disabled(busy)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .frame(maxWidth: 560)
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.card).shadow(color: .black.opacity(0.15), radius: 12, y: 4))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.border))
            .padding(.bottom, 18)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            // goes away by itself after a while: a question, not a task
            .task(id: prompt.id) {
                try? await Task.sleep(for: .seconds(20))
                if model.categoryRulePrompt?.id == prompt.id { model.categoryRulePrompt = nil }
            }
        }
    }
}
