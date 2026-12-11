import SwiftUI

/// Accessory tile in the style of the Home app: icon top left, name and status below.
/// Active tiles are bright, inactive ones are translucent Liquid Glass.
struct AccessoryTile: View {
    let title: String
    let status: String
    let systemImage: String
    var isActive = false
    var activeTint: Color = .orange
    /// Overrides `activeTint` for the icon circle, e.g. the light's scene color or a rainbow.
    var activeFill: AnyShapeStyle? = nil
    /// Color of the symbol in the active circle; dark on light circles.
    var activeSymbolColor: Color = .white
    var symbolAnimates = false
    /// The glass reacts to touches. Off for tiles with their own press feedback (light).
    var interactive = true
    /// A small symbol after the status, e.g. the color change speed.
    var statusSymbol: String? = nil
    /// Spoken instead of `status`, when the visible text leaves out something (light: "An"/"Aus").
    var accessibilityStatus: String? = nil
    @Environment(\.tileScale) private var scale

    var body: some View {
        VStack(alignment: .leading, spacing: 10 * scale) {
            ZStack {
                Circle()
                    .fill(isActive ? (activeFill ?? AnyShapeStyle(activeTint)) : AnyShapeStyle(.white.opacity(0.18)))
                    // A thin edge, so light colors (white scenes) stay visible on the bright tile.
                    .overlay { Circle().strokeBorder(.black.opacity(isActive ? 0.08 : 0), lineWidth: 1) }
                Image(systemName: systemImage)
                    .font(.system(size: 18 * scale, weight: .semibold))
                    .foregroundStyle(isActive ? activeSymbolColor : .white)
                    .symbolEffect(.rotate, options: .repeat(.continuous), isActive: symbolAnimates)
                    // A new view when the animation stops: otherwise the stopped fan kept turning after the symbol
                    // changed to the slashed one (seen on 2026-11-29).
                    .id(symbolAnimates)
            }
            .frame(width: 38 * scale, height: 38 * scale)

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(LidoStyle.tileTitleFont(scale: scale))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                HStack(spacing: 4) {
                    Text(status)
                    if let statusSymbol { Image(systemName: statusSymbol).imageScale(.small) }
                }
                    .font(LidoStyle.tileFont(.subheadline, size: 15, scale: scale))
                    .foregroundStyle(isActive ? Color.black.opacity(0.55) : .white.opacity(0.7))
                    .lineLimit(2)
            }
        }
        .foregroundStyle(isActive ? Color.black.opacity(0.85) : .white)
        .frame(maxWidth: .infinity, minHeight: LidoStyle.tileContentHeight * scale, maxHeight: LidoStyle.tileContentHeight * scale,
               alignment: .leading)
        .padding(14 * scale)
        .tileBackground(isActive: isActive, interactive: interactive)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: "\(title), \(accessibilityStatus ?? status)"))
    }
}

/// Large measurement tile, inspired by the glanceable numbers of HomeView and StandBy.
/// Only shown while the water values are valid. Otherwise the dashboard shows `WaterValuesPausedCard`.
struct MeasurementTile: View {
    let title: String
    let value: String
    let unit: String
    let target: String?
    let systemImage: String
    @Environment(\.tileScale) private var scale

    var body: some View {
        VStack(alignment: .leading, spacing: 6 * scale) {
            Label(title, systemImage: systemImage)
                .font(LidoStyle.tileTitleFont(scale: scale))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(.white.opacity(0.85))

            Spacer(minLength: 0)

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(size: 40 * scale, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text(unit)
                    .font(LidoStyle.tileFont(.title3.weight(.medium), size: 20, weight: .medium, scale: scale))
                    .foregroundStyle(.white.opacity(0.7))
            }
            .foregroundStyle(.white)
            .minimumScaleFactor(0.6)
            .lineLimit(1)

            Text(target.map { String(localized: "Soll \($0) \(unit)") } ?? " ")
                .font(LidoStyle.tileFont(.footnote.weight(.medium), size: 13, weight: .medium, scale: scale))
                .foregroundStyle(.white.opacity(0.7))
        }
        .frame(maxWidth: .infinity, minHeight: LidoStyle.tileContentHeight * scale, maxHeight: LidoStyle.tileContentHeight * scale,
               alignment: .leading)
        .padding(14 * scale)
        .tileBackground(isActive: false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        let text = "\(title) \(value) \(unit)"
        guard let target else { return text }
        return String(localized: "\(text), Sollwert \(target)")
    }
}

/// Replaces the four measurement tiles while the controller reports the water values as invalid
/// (filter pump off, e.g. all winter). Chosen by the user from three proposals on 2026-11-25.
/// During a filter backwash the pump runs but the controller does not measure; the card says so.
struct WaterValuesPausedCard: View {
    let targetTemperature: String?
    var backwash = false
    @Environment(\.tileScale) private var scale

    var body: some View {
        HStack(alignment: .center, spacing: 16 * scale) {
            // Same circle as the inactive accessory tiles, symbol in yellow as a gentle notice (user request).
            Image(systemName: backwash ? "arrow.triangle.2.circlepath" : "fanblades.slash.fill")
                .font(.system(size: 26 * scale, weight: .semibold))
                .foregroundStyle(.yellow)
                .frame(width: 56 * scale, height: 56 * scale)
                .background(.white.opacity(0.18), in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text("Keine Messung")
                    .font(LidoStyle.tileFont(.headline, size: 17, weight: .semibold, scale: scale))
                Group {
                    if backwash {
                        Text("Während der Rückspülung des Filters misst die Steuerung nicht.")
                    } else {
                        Text("Temperatur, pH, Chlor und Redox werden nur gemessen, wenn die Filterpumpe läuft.")
                    }
                }
                    .font(LidoStyle.tileFont(.subheadline, size: 15, scale: scale))
                    .foregroundStyle(.white.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
                if let targetTemperature {
                    Text("Solltemperatur \(targetTemperature) °C")
                        .font(LidoStyle.tileFont(.footnote.weight(.medium), size: 13, weight: .medium, scale: scale))
                        .foregroundStyle(.white.opacity(0.6))
                        .padding(.top, 2)
                }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(16 * scale)
        .frame(maxWidth: .infinity, alignment: .leading)
        .tileBackground(isActive: false)
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// Active tiles are bright, inactive ones Liquid Glass. The glass is always there and the bright fill fades
    /// over it, so switching keeps the view's identity: replacing the background view made the new glass appear
    /// with its own effect, which looked odd when switching the light off by tapping (user report).
    /// `interactive` lets the glass react to touches; tiles with their own press feedback turn it off.
    func tileBackground(isActive: Bool, interactive: Bool = true) -> some View {
        modifier(TileBackground(isActive: isActive, interactive: interactive))
    }
}

extension EnvironmentValues {
    /// False while a card is open: interactive glass reacts to touches even where hit testing is off, so the
    /// tiles behind the card grew when a button in the card was pressed (user report, 2026-11-28).
    @Entry var tilesReactToTouches = true
}

private struct TileBackground: ViewModifier {
    let isActive: Bool
    let interactive: Bool
    @Environment(\.tilesReactToTouches) private var reactsToTouches
    @Environment(\.tileScale) private var scale

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: LidoStyle.tileCornerRadius * scale, style: .continuous)
        content
            .background { shape.fill(.white.opacity(isActive ? 0.92 : 0)) }
            .glassEffect(.regular.interactive(interactive && reactsToTouches), in: shape)
    }
}

