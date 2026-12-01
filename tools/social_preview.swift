// Renders the social preview image of the repository (GitHub › Settings › Social preview), 1280 × 640.
// Everything important stays inside GitHub's recommended 80 px border; the phones may run off the bottom edge.
// Usage: swift tools/social_preview.swift <icon.png> <front-screenshot.png> <back-screenshot.png> <output.png>
import AppKit

let args = CommandLine.arguments
let (width, height) = (1280.0, 640.0)
let margin = 80.0
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width), pixelsHigh: Int(height), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
let context = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = context
context.imageInterpolation = .high

func color(_ hex: UInt32, _ alpha: Double = 1) -> NSColor {
    NSColor(srgbRed: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, alpha: alpha)
}
let navy = color(0x17274F), water = color(0x1F7AB8)

// Background: Ospa navy into pool water, like the app's dashboard, with soft waves at the bottom.
NSGradient(colors: [navy, color(0x1A3D6B), water])!.draw(in: NSRect(x: 0, y: 0, width: width, height: height), angle: -70)
func wave(y: Double, amplitude: Double, length: Double, phase: Double, alpha: Double) {
    let path = NSBezierPath()
    path.move(to: NSPoint(x: 0, y: 0))
    path.line(to: NSPoint(x: 0, y: y))
    var x = 0.0
    while x <= width {
        path.line(to: NSPoint(x: x, y: y + amplitude * sin((x / length + phase) * 2 * .pi)))
        x += 4
    }
    path.line(to: NSPoint(x: width, y: 0))
    path.close()
    NSColor.white.withAlphaComponent(alpha).setFill()
    path.fill()
}
wave(y: 150, amplitude: 18, length: 520, phase: 0.1, alpha: 0.05)
wave(y: 95, amplitude: 14, length: 430, phase: 0.55, alpha: 0.05)

// Phones on the right: the light card behind, the dashboard in front.
func phone(_ path: String, x: Double, top: Double, width w: Double, angle: Double, shadow: Double) {
    guard let image = NSImage(contentsOfFile: path) else { fatalError("missing \(path)") }
    let h = w * image.size.height / image.size.width
    let rect = NSRect(x: x, y: height - top - h, width: w, height: h)
    NSGraphicsContext.saveGraphicsState()
    let transform = NSAffineTransform()
    transform.translateX(by: rect.midX, yBy: rect.midY)
    transform.rotate(byDegrees: angle)
    transform.translateX(by: -rect.midX, yBy: -rect.midY)
    transform.concat()
    let radius = w * 0.13
    let bezel = NSBezierPath(roundedRect: rect.insetBy(dx: -7, dy: -7), xRadius: radius + 7, yRadius: radius + 7)
    let glow = NSShadow()
    glow.shadowColor = NSColor.black.withAlphaComponent(shadow)
    glow.shadowBlurRadius = 40
    glow.shadowOffset = NSSize(width: 0, height: -14)
    glow.set()
    color(0x0B1224).setFill()
    bezel.fill()
    NSShadow().set()
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).addClip()
    image.draw(in: rect)
    NSGraphicsContext.restoreGraphicsState()
}
phone(args[3], x: 760, top: 112, width: 236, angle: 6, shadow: 0.35)
phone(args[2], x: 930, top: 70, width: 262, angle: -4, shadow: 0.45)

// Text on the left, inside the border.
let icon = NSImage(contentsOfFile: args[1])!
let iconSize = 112.0
icon.draw(in: NSRect(x: margin - 6, y: height - margin - iconSize - 18, width: iconSize, height: iconSize))
func draw(_ text: String, size: Double, weight: NSFont.Weight, color c: NSColor, x: Double, top: Double, kern: Double = 0) -> Double {
    let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: c, .kern: kern]
    let string = NSAttributedString(string: text, attributes: attributes)
    let s = string.size()
    string.draw(at: NSPoint(x: x, y: height - top - s.height))
    return top + s.height
}
var top = draw("Lido", size: 104, weight: .bold, color: .white, x: margin - 4, top: 210, kern: -1.5)
top = draw("Pool control for the", size: 32, weight: .semibold, color: NSColor.white.withAlphaComponent(0.92), x: margin, top: top + 6)
top = draw("Ospa CompactControl Web S", size: 32, weight: .semibold, color: NSColor.white.withAlphaComponent(0.92), x: margin, top: top + 2)
_ = draw("iPhone · iPad · Mac   ·   Unofficial · Open source", size: 21, weight: .medium,
         color: color(0xBFD9F2), x: margin, top: top + 22)

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[4]))
