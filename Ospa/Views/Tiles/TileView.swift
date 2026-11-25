import SwiftUI

/// Accessory tile in the style of the Home app: icon top left, name and status below.
/// Active tiles are bright, inactive ones are translucent Liquid Glass.
struct AccessoryTile: View {
    let title: String
    let status: String
    let systemImage: String
    var isActive = false
    var activeTint: Color = .orange
    var symbolAnimates = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                Circle()
                    .fill(isActive ? activeTint : .white.opacity(0.18))
                Image(systemName: systemImage)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .symbolEffect(.rotate, options: .repeat(.continuous), isActive: symbolAnimates)
            }
            .frame(width: 38, height: 38)

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                Text(status)
                    .font(.subheadline)
                    .foregroundStyle(isActive ? Color.black.opacity(0.55) : .white.opacity(0.7))
                    .lineLimit(2)
            }
        }
        .foregroundStyle(isActive ? Color.black.opacity(0.85) : .white)
        .frame(maxWidth: .infinity, minHeight: 120, alignment: .leading)
        .padding(14)
        .tileBackground(isActive: isActive)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(status)")
    }
}

/// Large measurement tile, inspired by the glanceable numbers of HomeView and StandBy.
struct MeasurementTile: View {
    let title: String
    let value: String
    let unit: String
    let target: String?
    let systemImage: String
    /// False when the controller reports the water values as invalid (pump off).
    let isValid: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.85))

            Spacer(minLength: 0)

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(size: 40, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text(unit)
                    .font(.title3.weight(.medium))
                    .foregroundStyle(.white.opacity(0.7))
            }
            .foregroundStyle(.white.opacity(isValid ? 1 : 0.45))
            .minimumScaleFactor(0.6)
            .lineLimit(1)

            Group {
                if isValid {
                    if let target {
                        Text("Soll \(target) \(unit)")
                    } else {
                        Text(" ")
                    }
                } else {
                    Label("Pumpe aus", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.yellow)
                }
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(.white.opacity(0.7))
        }
        .frame(maxWidth: .infinity, minHeight: 140, alignment: .leading)
        .padding(14)
        .tileBackground(isActive: false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        var text = "\(title) \(value) \(unit)"
        if !isValid { text += ", ungültig, weil die Pumpe aus ist" } else if let target { text += ", Sollwert \(target)" }
        return text
    }
}

extension View {
    func tileBackground(isActive: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: OspaStyle.tileCornerRadius, style: .continuous)
        return Group {
            if isActive {
                background(.white.opacity(0.92), in: shape)
            } else {
                glassEffect(.regular.interactive(), in: shape)
            }
        }
    }
}
