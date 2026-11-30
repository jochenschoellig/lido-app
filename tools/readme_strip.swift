// Composes README image strips: screenshots with rounded corners and a soft shadow on an Ospa navy gradient,
// each with an English caption below.
//
// Usage: swift tools/readme_strip.swift <out.png> <columns> <screen height px> <corner radius in screenshot px>
//        [--crop <fraction of height to keep>] <image>=<caption> [<image>=<caption> …]
import AppKit
import CoreText

var args = Array(CommandLine.arguments.dropFirst())
let output = args.removeFirst()
let columns = Int(args.removeFirst())!
let screenHeight = CGFloat(Double(args.removeFirst())!)
let sourceRadius = CGFloat(Double(args.removeFirst())!)
var keep: CGFloat = 1
if args.first == "--crop" {
    args.removeFirst()
    keep = CGFloat(Double(args.removeFirst())!)
}
let items: [(CGImage, String)] = args.map { argument in
    let parts = argument.split(separator: "=", maxSplits: 1).map(String.init)
    let image = NSImage(contentsOfFile: parts[0])!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
    let cropped = image.cropping(to: CGRect(x: 0, y: 0, width: image.width, height: Int(CGFloat(image.height) * keep)))!
    return (cropped, parts.count > 1 ? parts[1] : "")
}

let scale = screenHeight / CGFloat(items[0].0.height)
let screenWidth = CGFloat(items[0].0.width) * scale
let radius = sourceRadius * scale
let gap: CGFloat = 72, padding: CGFloat = 96, captionHeight: CGFloat = 110
let rows = (items.count + columns - 1) / columns
let width = padding * 2 + CGFloat(columns) * screenWidth + CGFloat(columns - 1) * gap
let height = padding * 2 + CGFloat(rows) * (screenHeight + captionHeight) + CGFloat(rows - 1) * gap * 0.6

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let context = CGContext(data: nil, width: Int(width), height: Int(height), bitsPerComponent: 8, bytesPerRow: 0,
                        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

// Background: Ospa navy into pool water, with rounded corners so it sits nicely on GitHub's light and dark pages.
let backgroundPath = CGPath(roundedRect: CGRect(x: 0, y: 0, width: width, height: height),
                            cornerWidth: 48, cornerHeight: 48, transform: nil)
context.addPath(backgroundPath)
context.clip()
let gradient = CGGradient(colorsSpace: space, colors: [
    CGColor(srgbRed: 0x17 / 255, green: 0x27 / 255, blue: 0x4F / 255, alpha: 1),
    CGColor(srgbRed: 0x1A / 255, green: 0x45 / 255, blue: 0x78 / 255, alpha: 1),
    CGColor(srgbRed: 0x1F / 255, green: 0x7A / 255, blue: 0xB8 / 255, alpha: 1),
] as CFArray, locations: [0, 0.55, 1])!
context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: height), end: CGPoint(x: width, y: 0), options: [])
context.resetClip()

let font = CTFontCreateWithName("SF Pro Display Semibold" as CFString, 42, nil)
for (index, item) in items.enumerated() {
    let column = index % columns, row = index / columns
    let x = padding + CGFloat(column) * (screenWidth + gap)
    let top = padding + CGFloat(row) * (screenHeight + captionHeight + gap * 0.6)
    let frame = CGRect(x: x, y: height - top - screenHeight, width: screenWidth, height: screenHeight)
    let path = CGPath(roundedRect: frame, cornerWidth: radius, cornerHeight: radius, transform: nil)

    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -18), blur: 60,
                      color: CGColor(srgbRed: 0, green: 0, blue: 0.08, alpha: 0.55))
    context.addPath(path)
    context.setFillColor(CGColor(srgbRed: 0.09, green: 0.15, blue: 0.31, alpha: 1))
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(path)
    context.clip()
    context.interpolationQuality = .high
    context.draw(item.0, in: frame)
    context.restoreGState()

    // A thin light edge, like the glass of the device.
    context.addPath(path)
    context.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.18))
    context.setLineWidth(3)
    context.strokePath()

    let attributes: [NSAttributedString.Key: Any] = [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.95),
    ]
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: item.1, attributes: attributes))
    let textWidth = CTLineGetTypographicBounds(line, nil, nil, nil)
    context.textPosition = CGPoint(x: frame.midX - textWidth / 2, y: frame.minY - 70)
    CTLineDraw(line, context)
}

let image = context.makeImage()!
let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
try! data.write(to: URL(fileURLWithPath: output))
print("\(output): \(Int(width)) × \(Int(height))")
