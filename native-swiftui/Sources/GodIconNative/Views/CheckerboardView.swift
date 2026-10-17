import SwiftUI

struct CheckerboardView: View {
    var body: some View {
        Canvas { context, size in
            let tile: CGFloat = 10
            let light = Color(nsColor: .controlBackgroundColor)
            let dark = Color.secondary.opacity(0.06)

            for y in stride(from: CGFloat.zero, to: size.height, by: tile) {
                for x in stride(from: CGFloat.zero, to: size.width, by: tile) {
                    let isDark = (Int(x / tile) + Int(y / tile)).isMultiple(of: 2)
                    context.fill(
                        Path(CGRect(x: x, y: y, width: tile, height: tile)),
                        with: .color(isDark ? dark : light)
                    )
                }
            }
        }
    }
}
