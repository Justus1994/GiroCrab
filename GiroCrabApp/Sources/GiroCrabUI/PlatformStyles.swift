import SwiftUI

/// Side by side on Mac and iPad, one below the other on a phone.
func sideBySide(_ stacked: Bool, spacing: CGFloat = 14) -> AnyLayout {
    stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
            : AnyLayout(HStackLayout(alignment: .top, spacing: spacing))
}
