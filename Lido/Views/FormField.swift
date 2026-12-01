import SwiftUI

extension View {
    /// Text fields in forms like on the Mac: the title on the left, the input on the right (user request, 2026-12-01).
    /// The Mac already lays out a titled field that way; on iPhone and iPad a field in a form shows only a grey
    /// placeholder, so it gets the title as a label and right-aligned input, like "IP Address" in the iOS Wi-Fi settings.
    func formFieldLabel(_ title: LocalizedStringKey) -> some View {
        #if os(iOS)
        LabeledContent {
            self
                .labelsHidden()
                .multilineTextAlignment(.trailing)
        } label: {
            Text(title)
        }
        #else
        self
        #endif
    }
}

/// Forms on the pool background (setup page) look like on the Mac on iPhone and iPad too (user request, 2026-12-01):
/// translucent rows instead of opaque grey ones, white bold section titles, buttons as subtle capsules. The Mac draws
/// its grouped form like that by itself.
extension View {
    /// For a `Section` on the pool background: the rows let the background shine through.
    func poolFormSection() -> some View {
        #if os(iOS)
        listRowBackground(Color.white.opacity(0.08))
        #else
        self
        #endif
    }

    /// For the header text of such a section: white and bold, not small, grey and in capitals.
    func poolFormHeader() -> some View {
        #if os(iOS)
        font(.headline)
            .foregroundStyle(.primary)
            .textCase(nil)
        #else
        self
        #endif
    }

    /// For buttons in such a form: a subtle capsule with white text, like the Mac's bordered buttons.
    func poolFormButton() -> some View {
        #if os(iOS)
        buttonStyle(.bordered)
            .tint(.white)
        #else
        self
        #endif
    }
}
