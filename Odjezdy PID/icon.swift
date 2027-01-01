// Draws the app icon: swift icon.swift <folder.iconset>
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ c: NSColor) {
    c.setFill(); NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r).fill()
}
for (pt, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let px = pt * scale
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current!.cgContext.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
    let blue = NSColor(srgbRed: 0.05, green: 0.33, blue: 0.60, alpha: 1), dark = NSColor(white: 0.13, alpha: 1)
    box(100, 100, 824, 824, 185, blue)
    box(330, 225, 90, 110, 30, dark); box(604, 225, 90, 110, 30, dark)
    box(285, 280, 454, 500, 80, .white)
    box(335, 470, 354, 200, 30, blue)
    box(412, 700, 200, 40, 20, dark)
    let lamp = NSColor(srgbRed: 1, green: 0.75, blue: 0.2, alpha: 1)
    box(340, 350, 70, 70, 35, lamp); box(614, 350, 70, 70, 35, lamp)
    try rep.representation(using: .png, properties: [:])!
        .write(to: out.appendingPathComponent("icon_\(pt)x\(pt)\(scale == 2 ? "@2x" : "").png"))
}
