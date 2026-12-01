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
