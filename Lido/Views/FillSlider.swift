import SwiftUI

/// Vertical slider in the style of Apple Home (thermostat, dimmer): a wide capsule that fills from the bottom.
/// Dragging moves the value relative to where the finger started, so a touch never makes it jump.
struct FillSlider: View {
    let value: Double
    let range: ClosedRange<Double>
    /// Step for VoiceOver's increment and decrement.
    let step: Double
    let isEnabled: Bool
    /// Fill colors from bottom to top.
    let fill: [Color]
    let label: String
    let valueText: String
    let identifier: String
    /// Symbols at the top and bottom end of the track, e.g. fast and slow (speed slider).
    var topSymbol: String? = nil
    var bottomSymbol: String? = nil
    let onChange: (Double) -> Void
    let onDragging: (Bool) -> Void

    @State private var dragStart: Double?

    /// The lowest value still shows a visible fill (user request), so it is clear the slider can be grabbed.
    private static let minimumFill = 0.11

    private var span: Double { range.upperBound - range.lowerBound }
    private var fraction: Double {
        Self.minimumFill + (1 - Self.minimumFill) * (value - range.lowerBound) / span
    }

    var body: some View {
        GeometryReader { proxy in
            let height = proxy.size.height
            ZStack(alignment: .bottom) {
                Capsule().fill(.white.opacity(0.15))
                Rectangle()
                    .fill(LinearGradient(colors: fill, startPoint: .bottom, endPoint: .top))
                    .frame(height: max(height * fraction, 0))
                    .overlay(alignment: .top) {
                        Capsule()
                            .fill(.white)
                            .frame(width: 44, height: 5)
                            .padding(.top, 8)
                    }
            }
            .overlay {
                VStack {
                    if let topSymbol { Image(systemName: topSymbol).opacity(0.75) }
                    Spacer()
                    if let bottomSymbol { Image(systemName: bottomSymbol) }
                }
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.vertical, 22)
                .accessibilityHidden(true)
            }
            .clipShape(.capsule)
            .glassEffect(.regular, in: .capsule)
            .opacity(isEnabled ? 1 : 0.5)
            .contentShape(.capsule)
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { drag in
                        if dragStart == nil {
                            dragStart = value
                            onDragging(true)
                        }
                        let delta = -drag.translation.height / max(height * (1 - Self.minimumFill), 1) * span
                        onChange((dragStart ?? value) + delta)
                    }
                    .onEnded { _ in
                        dragStart = nil
                        onDragging(false)
                    }
            )
            .animation(.snappy(duration: 0.15), value: value)
        }
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
        .accessibilityValue(valueText)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onChange(value + step); onDragging(false)
            case .decrement: onChange(value - step); onDragging(false)
            @unknown default: break
            }
        }
    }
}
