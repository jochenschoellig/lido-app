import SwiftUI

/// Shared colors and metrics. Ospa navy is the brand color of the controller's web app, kept for recognition.
enum LidoStyle {
    static let navy = Color("OspaNavy")
    static let water = Color(red: 0x1F / 255, green: 0x7A / 255, blue: 0xB8 / 255)
    static let tileCornerRadius: CGFloat = 24
    /// Height of the overlay cards. All cards are equally high (user request); the large control in the middle
    /// takes the remaining space. The layout of all cards is in `Views/CardLayout.swift`.
    static let cardHeight: CGFloat = 520
    static let tileMinWidth: CGFloat = 160
    /// All tiles share this content height (plus padding).
    static let tileContentHeight: CGFloat = 120
    static let spacing: CGFloat = 12
    /// Column width at which the tiles have their base size (an iPhone in portrait, two columns). Wider columns
    /// scale the tiles up to `maxTileScale` (`EnvironmentValues.tileScale`).
    static let tileReferenceWidth: CGFloat = 175
    static let maxTileScale: CGFloat = 1.5
    static let dashboardMaxWidth: CGFloat = 1100
    static let dashboardPadding: CGFloat = 20
    /// Tile titles (user decision on 2026-11-26): 16 pt on iPhone and iPad. On the Mac they must not be
    /// larger than the window title "Pool", which macOS draws at 15 pt bold in the unified toolbar.
    #if os(macOS)
    static let tileTitleSize: CGFloat = 15
    #else
    static let tileTitleSize: CGFloat = 16
    #endif

    /// Tile title at the tile scale (`EnvironmentValues.tileScale`).
    static func tileTitleFont(scale: CGFloat) -> Font { .system(size: tileTitleSize * scale, weight: .semibold) }

    /// A text style at the tile scale: unchanged at 1 (keeps Dynamic Type on iPhone and Mac), otherwise the style's
    /// default size times the scale.
    static func tileFont(_ style: Font, size: CGFloat, weight: Font.Weight = .regular, scale: CGFloat) -> Font {
        scale == 1 ? style : .system(size: size * scale, weight: weight)
    }
}

extension EnvironmentValues {
    /// Size of the dashboard tiles relative to an iPhone in portrait; grows with the column width (iPad, iPhone Duo
    /// inner display), so the tiles fill wide screens instead of their top quarter (2026-12-03).
    @Entry var tileScale: CGFloat = 1
}

/// Dashboard background, like a Home wallpaper: deep Ospa navy fading into pool water.
struct PoolBackground: View {
    var body: some View {
        LinearGradient(
            colors: [LidoStyle.navy, Color(red: 0.10, green: 0.27, blue: 0.47), LidoStyle.water],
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
    /// Formats a measured value with a fixed number of fraction digits in the user's locale.
    func formatted(digits: Int) -> String {
        formatted(.number.precision(.fractionLength(digits)))
    }
}
