// Renders the placeholder app icon: Ospa navy to water blue gradient with a white wave symbol.
// Usage: swift tools/make_app_icon.swift <output.png>
import AppKit

let size = 1024.0
let output = CommandLine.arguments[1]
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let rect = NSRect(x: 0, y: 0, width: size, height: size)
let navy = NSColor(srgbRed: 0x17 / 255, green: 0x27 / 255, blue: 0x4F / 255, alpha: 1)
let water = NSColor(srgbRed: 0x1F / 255, green: 0x7A / 255, blue: 0xB8 / 255, alpha: 1)
NSGradient(starting: water, ending: navy)!.draw(in: rect, angle: -90)
let config = NSImage.SymbolConfiguration(pointSize: 520, weight: .semibold)
    .applying(.init(paletteColors: [.white]))
if let symbol = NSImage(systemSymbolName: "water.waves", accessibilityDescription: nil)?.withSymbolConfiguration(config) {
    let s = symbol.size
    symbol.draw(in: NSRect(x: (size - s.width) / 2, y: (size - s.height) / 2, width: s.width, height: s.height))
}
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
