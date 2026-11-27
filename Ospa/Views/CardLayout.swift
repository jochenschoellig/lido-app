import SwiftUI

extension View {
    /// Size and title of a card's content. On iOS the card sits in `TileZoomOverlay`, which gives it a native
    /// navigation bar without background: the title goes there (`navigationTitle`) and the content fills the
    /// rest of `OspaStyle.cardHeight`. The Mac popover has no navigation bar, so `CardInlineTitle` shows it there.
    func cardLayout(title: String) -> some View {
        #if os(macOS)
        padding(20)
            .frame(width: 300, height: OspaStyle.cardHeight)
        #else
        padding([.horizontal, .bottom], 20)
            .padding(.top, 4)
            .frame(maxHeight: .infinity)
            .navigationTitle(title)
        #endif
    }
}

/// The card's title above its big value, only on the Mac (on iOS it is in the navigation bar, see `cardLayout`).
struct CardInlineTitle: View {
    let title: String

    init(_ title: String) { self.title = title }

    var body: some View {
        #if os(macOS)
        Text(title)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)
        #endif
    }
}
