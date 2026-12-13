// Turns a finished app icon picture into an icon set, without cutting it.
//
//   swift script/make_app_icon.swift [--body] <finished icon.png> <out AppIcon.iconset>
//
// --body: the picture is the icon's shape filling the whole square (as
// iconzzz exports it). It is scaled, whole and uncut, to Apple's icon body,
// 824 inside 1024, centred, so it sits in the Dock like the system's icons.
//
// The picture is used exactly as it is: no crop, no mask, no plate, no
// effects. It must be square and at least 1024 px (it is only ever scaled
// down, never up), with its own clear background where the icon has none,
// already laid out the way it should sit in the Dock. Each size is a plain
// high-quality scale of the whole picture, in sRGB.
//
// To ship it: `iconutil -c icns <AppIcon.iconset> -o AppIcon.icns`, put the
// .icns in the app's Resources as CFBundleIconFile, and leave out
// CFBundleIconName, so macOS shows the picture as drawn. (An Icon Composer
// document, the route build_and_run.sh uses today, gets the system's glass
// edge light on top.)
import AppKit

var args = CommandLine.arguments
let toBody = args.contains("--body")
args.removeAll { $0 == "--body" }
guard args.count == 3 else {
    FileHandle.standardError.write("usage: make_app_icon.swift [--body] <finished icon.png> <out AppIcon.iconset>\n".data(using: .utf8)!)
    exit(2)
}
guard let data = FileManager.default.contents(atPath: args[1]),
      let source = NSBitmapImageRep(data: data)?.cgImage else {
    FileHandle.standardError.write("Could not read \(args[1]) as a picture.\n".data(using: .utf8)!)
    exit(1)
}
guard source.width == source.height else {
    FileHandle.standardError.write("The picture is \(source.width) x \(source.height); an app icon picture must be square. Nothing was written.\n".data(using: .utf8)!)
    exit(1)
}
guard source.width >= 1024 else {
    FileHandle.standardError.write("The picture is \(source.width) px; it needs at least 1024 px (it is never scaled up). Nothing was written.\n".data(using: .utf8)!)
    exit(1)
}

let out = URL(fileURLWithPath: args[2], isDirectory: true)
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                            space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.interpolationQuality = .high
        // Apple's body is 824 of 1024: the margin is 100/1024 of each side.
        let inset = toBody ? Double(pixels) * 100 / 1024 : 0
        ctx.draw(source, in: CGRect(x: 0, y: 0, width: pixels, height: pixels).insetBy(dx: inset, dy: inset))
        let name = scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@2x.png"
        let png = NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
        try png.write(to: out.appendingPathComponent(name))
    }
}
print("Wrote \(out.path)")
