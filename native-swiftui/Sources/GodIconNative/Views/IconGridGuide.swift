import SwiftUI

/// Apple's app icon grid, drawn over the crop preview when View › Show Icon
/// Grid is on (Kika, 13 Dec: "the lines like in composer").
///
/// Drawn from numbers alone, measured on the 1024 pt icon body of Apple's
/// iOS 27 icon template: a line every 128, both diagonals, and three circles
/// around the middle of 820, 512 and 204. No Apple file is part of the app.
struct IconGridGuide: View {
    static let defaultsKey = "showIconGrid"

    /// The body the numbers are measured on.
    private static let body: CGFloat = 1024
    private static let step: CGFloat = 128
    private static let circles: [CGFloat] = [820, 512, 204]

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / Self.body
            let side = Self.body * scale
            let origin = CGPoint(x: (size.width - side) / 2, y: (size.height - side) / 2)
            var path = Path()
            var at = Self.step
            while at < Self.body {
                let p = at * scale
                path.move(to: CGPoint(x: origin.x + p, y: origin.y))
                path.addLine(to: CGPoint(x: origin.x + p, y: origin.y + side))
                path.move(to: CGPoint(x: origin.x, y: origin.y + p))
                path.addLine(to: CGPoint(x: origin.x + side, y: origin.y + p))
                at += Self.step
            }
            path.move(to: origin)
            path.addLine(to: CGPoint(x: origin.x + side, y: origin.y + side))
            path.move(to: CGPoint(x: origin.x + side, y: origin.y))
            path.addLine(to: CGPoint(x: origin.x, y: origin.y + side))
            let middle = CGPoint(x: origin.x + side / 2, y: origin.y + side / 2)
            for diameter in Self.circles {
                let r = diameter * scale / 2
                path.addEllipse(in: CGRect(x: middle.x - r, y: middle.y - r, width: r * 2, height: r * 2))
            }
            // A hairline in the accent, light enough to crop through.
            context.stroke(path, with: .color(IconTheme.accent.opacity(0.7)), lineWidth: 0.75)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
