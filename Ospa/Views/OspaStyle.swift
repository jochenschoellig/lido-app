import SwiftUI

/// Shared colors and metrics. Ospa navy is the brand color from the original web app.
enum OspaStyle {
    static let navy = Color("OspaNavy")
    static let water = Color(red: 0x1F / 255, green: 0x7A / 255, blue: 0xB8 / 255)
    static let tileCornerRadius: CGFloat = 24
    /// Height of the overlay cards (temperature, light). All cards are equally high (user request); the large
    /// control in the middle takes the remaining space, and one line at the bottom is kept for messages.
    static let cardHeight: CGFloat = 520
    /// Room for "Wird übernommen …" or an error at the bottom of a card, so a message never moves the content.
    static let cardStatusHeight: CGFloat = 22
    static let tileMinWidth: CGFloat = 160
    /// All tiles share this content height (plus padding).
    static let tileContentHeight: CGFloat = 120
    static let spacing: CGFloat = 12
    /// Tile titles (user decision on 2026-11-26): 16 pt on iPhone and iPad. On the Mac they must not be
    /// larger than the window title "Pool", which macOS draws at 15 pt bold in the unified toolbar.
    #if os(macOS)
    static let tileTitleFont: Font = .system(size: 15, weight: .semibold)
    #else
    static let tileTitleFont: Font = .system(size: 16, weight: .semibold)
    #endif
}

/// Dashboard background, like a Home wallpaper: deep Ospa navy fading into pool water.
struct PoolBackground: View {
    var body: some View {
        LinearGradient(
            colors: [OspaStyle.navy, Color(red: 0.10, green: 0.27, blue: 0.47), OspaStyle.water],
            startPoint: .top,
            endPoint: .bottom
        )
        .overlay(alignment: .bottom) {
            Image(systemName: "water.waves")
                .resizable()
                .scaledToFit()
                .foregroundStyle(.white.opacity(0.05))
                .padding(.horizontal, -40)
                .offset(y: 60)
                .accessibilityHidden(true)
        }
        .ignoresSafeArea()
    }
}

extension Double {
    /// Formats a measured value with a fixed number of fraction digits in the German locale.
    func formatted(digits: Int) -> String {
        formatted(.number.precision(.fractionLength(digits)).locale(Locale(identifier: "de_DE")))
    }
}
