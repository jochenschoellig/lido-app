import SwiftUI

/// Shared colors and metrics. Ospa navy is the brand color from the original web app.
enum OspaStyle {
    static let navy = Color("OspaNavy")
    static let water = Color(red: 0x1F / 255, green: 0x7A / 255, blue: 0xB8 / 255)
    static let tileCornerRadius: CGFloat = 24
    static let tileMinWidth: CGFloat = 160
    /// All tiles share this content height (plus padding), so they can later be rearranged freely.
    static let tileContentHeight: CGFloat = 120
    static let spacing: CGFloat = 12
    /// Tile titles: 18 pt semibold. 20 pt (option B) cut off "Temperatur" on the iPhone Duo outer display;
    /// 19 pt only just fit there, 18 pt leaves room (user feedback on 2026-11-26).
    static let tileTitleFont: Font = .system(size: 18, weight: .semibold)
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
