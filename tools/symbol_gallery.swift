// Renders a gallery of SF Symbols in the app's tile style (icon in a circle, label below).
// Usage: swift tools/symbol_gallery.swift <output.png> <title> "<label>|<symbol>|<active 0/1>|<hex tint>" ...
import AppKit

let args = Array(CommandLine.arguments.dropFirst())
let output = args[0], title = args[1]
let items = args.dropFirst(2).map { $0.split(separator: "|", omittingEmptySubsequences: false).map(String.init) }

func color(_ hex: String) -> NSColor {
    let v = Int(hex, radix: 16) ?? 0xFFFFFF
    return NSColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
}

let columns = 4, cellW = 300.0, cellH = 220.0, header = 90.0, pad = 30.0
let rows = (items.count + columns - 1) / columns
let width = pad * 2 + cellW * Double(columns), height = header + pad + cellH * Double(rows)
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width), pixelsHigh: Int(height), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
let ctx = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = ctx
ctx.cgContext.translateBy(x: 0, y: height); ctx.cgContext.scaleBy(x: 1, y: -1)
let flipped = NSGraphicsContext(cgContext: ctx.cgContext, flipped: true)
NSGraphicsContext.current = flipped
NSGradient(starting: color("17274F"), ending: color("1F7AB8"))!.draw(in: NSRect(x: 0, y: 0, width: width, height: height), angle: 90)
(title as NSString).draw(at: NSPoint(x: pad, y: 28), withAttributes: [.font: NSFont.systemFont(ofSize: 34, weight: .bold), .foregroundColor: NSColor.white])

for (i, item) in items.enumerated() {
    let label = item[0], symbol = item[1], active = item[2] == "1", tint = color(item[3])
    let x = pad + Double(i % columns) * cellW, y = header + Double(i / columns) * cellH
    let tile = NSRect(x: x + 10, y: y + 10, width: cellW - 20, height: cellH - 20)
    (active ? NSColor.white.withAlphaComponent(0.92) : NSColor.white.withAlphaComponent(0.12)).setFill()
    NSBezierPath(roundedRect: tile, xRadius: 28, yRadius: 28).fill()
    let circle = NSRect(x: tile.minX + 20, y: tile.minY + 20, width: 76, height: 76)
    (active ? tint : NSColor.white.withAlphaComponent(0.18)).setFill()
    NSBezierPath(ovalIn: circle).fill()
    let config = NSImage.SymbolConfiguration(pointSize: 36, weight: .semibold)
    if let template = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(config) {
        // Tint the monochrome template white, keeping knocked-out details (e.g. the checkmark in a filled circle).
        let image = NSImage(size: template.size, flipped: false) { rect in
            template.draw(in: rect)
            NSColor.white.set()
            rect.fill(using: .sourceAtop)
            return true
        }
        let s = image.size
        image.draw(in: NSRect(x: circle.midX - s.width / 2, y: circle.midY - s.height / 2, width: s.width, height: s.height),
                   from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    } else {
        ("?" as NSString).draw(at: NSPoint(x: circle.midX - 8, y: circle.midY - 14), withAttributes: [.font: NSFont.systemFont(ofSize: 24), .foregroundColor: NSColor.red])
    }
    let textColor = active ? NSColor.black.withAlphaComponent(0.85) : NSColor.white
    (label as NSString).draw(in: NSRect(x: tile.minX + 20, y: tile.maxY - 78, width: tile.width - 30, height: 30),
                             withAttributes: [.font: NSFont.systemFont(ofSize: 22, weight: .semibold), .foregroundColor: textColor])
    (symbol as NSString).draw(in: NSRect(x: tile.minX + 20, y: tile.maxY - 46, width: tile.width - 30, height: 26),
                              withAttributes: [.font: NSFont.monospacedSystemFont(ofSize: 14, weight: .regular), .foregroundColor: textColor.withAlphaComponent(0.6)])
}
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
