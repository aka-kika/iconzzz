// Draws the DMG window background: a soft light canvas, a quiet arrow from the
// app to Applications, one line of instruction. Run from native-swiftui/:
//   swift script/make_dmg_background.swift
// Writes Resources/dmg/background.tiff (1x + 2x) for create-dmg.
import AppKit

let size = NSSize(width: 640, height: 400)
let appCenter = NSPoint(x: 170, y: 190)      // create-dmg --icon position, top-left origin
let appsCenter = NSPoint(x: 470, y: 190)     // --app-drop-link position

func render(scale: CGFloat) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let flip = { (p: NSPoint) in NSPoint(x: p.x, y: size.height - p.y) }

    // Canvas: near-white with the faintest lavender at the bottom.
    NSGradient(colors: [NSColor(srgbRed: 0.985, green: 0.985, blue: 0.992, alpha: 1),
                        NSColor(srgbRed: 0.945, green: 0.948, blue: 0.985, alpha: 1)])!
        .draw(in: NSRect(origin: .zero, size: size), angle: -90)

    // Arrow: a rounded line with a soft chevron, between the two icons.
    let accent = NSColor(srgbRed: 0.62, green: 0.66, blue: 0.93, alpha: 1)
    accent.setStroke()
    let a = flip(NSPoint(x: appCenter.x + 88, y: appCenter.y))
    let b = flip(NSPoint(x: appsCenter.x - 88, y: appsCenter.y))
    let line = NSBezierPath()
    line.move(to: a); line.line(to: b)
    line.lineWidth = 3; line.lineCapStyle = .round
    line.stroke()
    let head = NSBezierPath()
    head.move(to: NSPoint(x: b.x - 11, y: b.y + 10)); head.line(to: b); head.line(to: NSPoint(x: b.x - 11, y: b.y - 10))
    head.lineWidth = 3; head.lineCapStyle = .round; head.lineJoinStyle = .round
    head.stroke()

    // One line of instruction.
    let text = "Drag iconzzz into Applications" as NSString
    let style = NSMutableParagraphStyle(); style.alignment = .center
    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 14, weight: .medium),
        .foregroundColor: NSColor(srgbRed: 0.45, green: 0.47, blue: 0.56, alpha: 1),
        .paragraphStyle: style,
    ]
    text.draw(in: NSRect(x: 0, y: size.height - 318, width: size.width, height: 22), withAttributes: attrs)

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let out = URL(fileURLWithPath: "Resources/dmg", isDirectory: true)
for (scale, name) in [(1.0, "background.png"), (2.0, "background@2x.png")] {
    try! render(scale: scale).representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name))
}
let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/tiffutil")
task.arguments = ["-cathidpicheck", "Resources/dmg/background.png", "Resources/dmg/background@2x.png", "-out", "Resources/dmg/background.tiff"]
try! task.run(); task.waitUntilExit()
print("Wrote Resources/dmg/background.tiff")
