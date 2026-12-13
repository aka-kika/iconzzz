import SwiftUI

/// Scroll bars are hidden unless Settings › General › Show scroll bars is on
/// (Design Ops: `scrollBars.standard` hidden, the switch off).
enum ScrollBars {
    static let key = "showScrollBars"
}

struct QuietScrollBars: ViewModifier {
    @AppStorage(ScrollBars.key) private var showScrollBars = false

    func body(content: Content) -> some View {
        content.scrollIndicators(showScrollBars ? .automatic : .never)
    }
}

extension View {
    func quietScrollBars() -> some View { modifier(QuietScrollBars()) }
}
