// Renders the badge layer of the Lido Alpha and Beta icons: a coloured capsule with dark text on a transparent 1024 canvas.
// Usage: swift tools/icon/make_badge.swift <text> <capsule colour as hex> <output.png>
//   Alpha (direct installs): swift tools/icon/make_badge.swift ALPHA FFB333 Lido/AppIconAlpha.icon/Assets/alpha.png
//   Beta (TestFlight):       swift tools/icon/make_badge.swift BETA 5CE0B8 Lido/AppIconBeta.icon/Assets/beta.png
import AppKit

let size = 1024.0
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let args = CommandLine.arguments
let hex = UInt32(args[2], radix: 16)!
// Above the waves (they are moved down in the badge icons), inside the rounded icon shape.
let capsule = NSRect(x: (size - 660) / 2, y: 1024 - 150 - 190, width: 660, height: 190)
NSColor(srgbRed: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, alpha: 1).setFill()
NSBezierPath(roundedRect: capsule, xRadius: capsule.height / 2, yRadius: capsule.height / 2).fill()
let font = NSFont.systemFont(ofSize: 128, weight: .heavy)
let text = NSAttributedString(string: args[1], attributes: [
    .font: font, .kern: 12,
    .foregroundColor: NSColor(srgbRed: 0x17 / 255, green: 0x27 / 255, blue: 0x4F / 255, alpha: 1),
])
let textSize = text.size()
text.draw(at: NSPoint(x: capsule.midX - textSize.width / 2 + 5, y: capsule.midY - textSize.height / 2 + 2))
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[3]))
