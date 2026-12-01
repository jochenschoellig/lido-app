// Renders the "ALPHA" badge layer of the Lido Alpha icon: an orange capsule with dark text on a transparent 1024 canvas.
// Usage: swift tools/icon/make_alpha_badge.swift <output.png>
import AppKit

let size = 1024.0
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
// Above the waves (they are moved down in AppIconAlpha.icon), inside the rounded icon shape.
let capsule = NSRect(x: (size - 660) / 2, y: 1024 - 150 - 190, width: 660, height: 190)
NSColor(srgbRed: 1, green: 0.70, blue: 0.20, alpha: 1).setFill()
NSBezierPath(roundedRect: capsule, xRadius: capsule.height / 2, yRadius: capsule.height / 2).fill()
let font = NSFont.systemFont(ofSize: 128, weight: .heavy)
let text = NSAttributedString(string: "ALPHA", attributes: [
    .font: font, .kern: 12,
    .foregroundColor: NSColor(srgbRed: 0x17 / 255, green: 0x27 / 255, blue: 0x4F / 255, alpha: 1),
])
let textSize = text.size()
text.draw(at: NSPoint(x: capsule.midX - textSize.width / 2 + 5, y: capsule.midY - textSize.height / 2 + 2))
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
