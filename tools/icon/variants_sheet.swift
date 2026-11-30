// Lays the ictool renders <dir>/<iOS|macOS>-<rendition>.png side by side on light and dark backdrops.
// Usage: swift tools/icon/variants_sheet.swift <dir> <output.png>
import AppKit
let dir = CommandLine.arguments[1], out = CommandLine.arguments[2]
let rends = ["Default","Dark","ClearLight","ClearDark","TintedLight","TintedDark"]
let labels = ["Hell","Dunkel","Klar hell","Klar dunkel","Getönt hell","Getönt dunkel"]
let plats = ["iOS","macOS"]
let cell = 300.0, W = cell * 6, H = cell * 2 + 40
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W), pixelsHigh: Int(H), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
for (c, r) in rends.enumerated() {
  let dark = r.hasSuffix("Dark")
  let bg = dark ? NSGradient(starting: NSColor(white: 0.08, alpha: 1), ending: NSColor(red: 0.15, green: 0.1, blue: 0.25, alpha: 1))!
                : NSGradient(starting: NSColor(red: 0.95, green: 0.75, blue: 0.55, alpha: 1), ending: NSColor(red: 0.55, green: 0.8, blue: 0.75, alpha: 1))!
  bg.draw(in: NSRect(x: Double(c) * cell, y: 0, width: cell, height: H), angle: -60)
  for (row, p) in plats.enumerated() {
    if let img = NSImage(contentsOfFile: "\(dir)/\(p)-\(r).png") {
      img.draw(in: NSRect(x: Double(c) * cell + 22, y: H - 40 - Double(row + 1) * cell + 22, width: 256, height: 256))
    }
  }
  let a: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 22, weight: .semibold), .foregroundColor: dark ? NSColor.white : NSColor.black]
  (labels[c] as NSString).draw(at: NSPoint(x: Double(c) * cell + 20, y: H - 32), withAttributes: a)
}
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
