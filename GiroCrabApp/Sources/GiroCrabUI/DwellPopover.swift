import SwiftUI

/// One way to open things everywhere: resting the pointer on a sign, tab or symbol opens its window
/// downwards; leaving both closes it again. A click works too (docs/SEITENLEISTE_UI.md).
struct DwellPopover<Window: View>: ViewModifier {
    @Binding var isPresented: Bool
    var enabled = true
    /// Distance from the source's left edge to its text: the window's rows then start exactly below it.
    var textInset: CGFloat?
    @ViewBuilder let window: () -> Window
    @State private var overSource = false
    @State private var overWindow = false
    @State private var pending: Task<Void, Never>?

    static var openDelay: Duration { .milliseconds(350) }
    static var closeDelay: Duration { .milliseconds(350) }

    func body(content: Content) -> some View {
        content
            #if os(macOS)
            .onHover { overSource = $0; update() }
            #endif
            .capturablePopover(isPresented: $isPresented, attachmentAnchor: anchor, arrowEdge: .bottom) {
                window()
                    #if os(macOS)
                    .presentationBackground(Theme.card) // the system's grey leaves small text hard to read
                    .onHover { overWindow = $0; update() }
                    #endif
            }
            .onDisappear { pending?.cancel() }
    }

    /// A popover centres itself on its anchor, so the anchor sits half a window right of the common text edge.
    private var anchor: PopoverAttachmentAnchor {
        guard let textInset else { return .rect(.bounds) }
        let middle = textInset + DwellWindow.width / 2 - DwellWindow.padding - DwellRow.inset
        return .rect(.rect(CGRect(x: middle - 1, y: 0, width: 2, height: 24)))
    }

    private func update() {
        pending?.cancel()
        let inside = overSource || overWindow
        guard inside != isPresented, enabled || !inside else { return }
        pending = Task { @MainActor in
            try? await Task.sleep(for: inside ? Self.openDelay : Self.closeDelay)
            guard !Task.isCancelled, inside == (overSource || overWindow) else { return }
            isPresented = inside
        }
    }
}

extension View {
    func dwellPopover(isPresented: Binding<Bool>, enabled: Bool = true, textInset: CGFloat? = nil,
                      @ViewBuilder window: @escaping () -> some View) -> some View {
        modifier(DwellPopover(isPresented: isPresented, enabled: enabled, textInset: textInset, window: window))
    }
}

/// Measures of the windows below the tabs.
enum DwellWindow {
    static let width: CGFloat = 212
    static let padding: CGFloat = 6
}

/// A row of such a window: text left, check mark right.
struct DwellRow: View {
    let title: Text
    var chosen = false
    var note: String?
    var isNew = false
    var redaction: ReportRedaction = []
    static let inset: CGFloat = 10
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                title.fontWeight(chosen ? .semibold : .regular).lineLimit(1).sensitive(redaction)
                    .overlay(alignment: .topTrailing) {
                        if isNew { Circle().fill(Theme.newDot).frame(width: 6, height: 6).offset(x: 8, y: -1) }
                    }
                Spacer(minLength: 12)
                if let note, !chosen { Text(verbatim: note).foregroundStyle(Theme.secondary).monospacedDigit() }
                else {
                Image(systemName: "checkmark").appFont(.caption, weight: .semibold)
                    .foregroundStyle(Theme.accent).opacity(chosen ? 1 : 0)
                }
            }
            .padding(.horizontal, Self.inset)
            .frame(minHeight: 28)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(hovered ? Theme.selection : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}
