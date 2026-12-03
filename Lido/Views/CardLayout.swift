import SwiftUI

/// The common layout of all overlay cards (row "B" of the user's design, 2026-11-28): everything except the X
/// starts below the X, the large control fills the middle, and the bottom row with the large buttons has the same
/// height and position in every card, 20 pt above the bottom edge. There is no status line: a message
/// ("Wird übernommen …", an error, a lock) temporarily replaces the detail line under the big value.
extension LidoStyle {
    static let cardPadding: CGFloat = 20
    /// Below the X (or back and save buttons), so the header never runs into them.
    static var cardTopPadding: CGFloat { CardCloseButton.inset + CardCloseButton.diameter }
    static let cardSpacing: CGFloat = 16
    /// The bottom row with the large buttons, the same in every card.
    static let cardControlHeight: CGFloat = 56
    static let cardDetailHeight: CGFloat = 20
    static let cardValueFont = Font.system(size: 36, weight: .semibold, design: .rounded)
    /// Width of the large vertical sliders and switches.
    static let cardSliderWidth: CGFloat = 104
}

extension View {
    /// Padding of a card's content: below the X at the top, `cardPadding` elsewhere.
    func cardContentPadding() -> some View {
        padding(.top, LidoStyle.cardTopPadding)
            .padding([.horizontal, .bottom], LidoStyle.cardPadding)
    }

    #if os(macOS)
    /// Mac popovers: slightly navy like the cards on iOS, so a bright tile behind does not shine through and wash
    /// out the text (filter pump tile under the temperature popover, 2026-12-03).
    func cardPopoverBackground() -> some View {
        background(LidoStyle.navy.opacity(0.55))
    }
    #endif

    /// The bottom row of a card, always `cardControlHeight` high, also when it is empty.
    func cardControlRow() -> some View {
        frame(maxWidth: .infinity)
            .frame(height: LidoStyle.cardControlHeight)
    }
}

/// The header of a card: a small title, the big value and one detail line. The detail line always takes its
/// height, so a message replacing it never moves the content.
struct CardHeader<Title: View, Value: View, Detail: View>: View {
    @ViewBuilder let title: Title
    @ViewBuilder let value: Value
    @ViewBuilder let detail: Detail

    var body: some View {
        VStack(spacing: 2) {
            title
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            value
                .font(LidoStyle.cardValueFont)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            // A fixed frame on an empty view alone would reserve nothing, hence the clear color.
            Color.clear
                .frame(height: LidoStyle.cardDetailHeight)
                .overlay {
                    detail
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
        }
        .frame(maxWidth: .infinity)
    }
}

/// "Wird übernommen …" with a small spinner, for the detail line.
struct CardProgressMessage: View {
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            ProgressView().controlSize(.small)
            Text(text)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

/// A segmented switch exactly `cardControlHeight` high like the large buttons of the other cards (the system's
/// segmented picker cannot be made that high). Used for "Farbe"/"Farbwechsel" and the filter pump.
struct CardSegmentedSwitch<Value: Hashable>: View {
    struct Option {
        let title: LocalizedStringKey
        let value: Value
        let identifier: String
    }

    @Binding var selection: Value
    let options: [Option]

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.value) { option in
                let selected = option.value == selection
                Button { selection = option.value } label: {
                    Text(option.title)
                        .font(.headline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background {
                            if selected { Capsule().fill(.white.opacity(0.25)) }
                        }
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier(option.identifier)
            }
        }
        .padding(4)
        .frame(height: LidoStyle.cardControlHeight)
        .glassEffect(.regular, in: .capsule)
        .opacity(isEnabled ? 1 : 0.4)
        .animation(.snappy, value: selection)
        .accessibilityElement(children: .contain)
    }
}
