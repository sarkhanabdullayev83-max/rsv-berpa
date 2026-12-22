import AppKit

// Draws the 1024 px app icon: a play mark inside a repair arrow.
let side = 1024.0
let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8,
    samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
NSGradient(starting: NSColor(red: 0.10, green: 0.45, blue: 0.55, alpha: 1),
           ending: NSColor(red: 0.04, green: 0.17, blue: 0.27, alpha: 1))!.draw(in: tile, angle: -90)

func symbol(_ name: String, _ points: Double, _ color: NSColor, _ center: NSPoint) {
    let config = NSImage.SymbolConfiguration(pointSize: points, weight: .semibold)
        .applying(.init(paletteColors: [color]))
    let glyph = NSImage(systemSymbolName: name, accessibilityDescription: nil)!.withSymbolConfiguration(config)!
    glyph.draw(at: NSPoint(x: center.x - glyph.size.width / 2, y: center.y - glyph.size.height / 2),
               from: .zero, operation: .sourceOver, fraction: 1)
}
symbol("arrow.counterclockwise", 480, .white, NSPoint(x: 512, y: 530))
symbol("play.fill", 150, NSColor(red: 1, green: 0.72, blue: 0.25, alpha: 1), NSPoint(x: 520, y: 500))
try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
