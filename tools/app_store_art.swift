// Renders the App Store images from raw screenshots (tools/app_store_screenshots.sh) and a JSON spec.
// Usage: swift tools/app_store_art.swift <spec.json> <output folder>
//
// Spec: {"width": 1320, "height": 2868, "icon": "build/appstore/icon.png",
//        "slides": [{"name": "1-hero", "headline": "…", "subline": "…", "screenshot": "…png",
//                    "layout": "hero" | "phone" | "features",
//                    "features": [{"symbol": "lock.fill", "title": "…", "detail": "…"}],
//                    "callout": {"crop": [x, y, w, h], "scale": 1.3, "center": [x, y]}}]}
// Headlines must take exactly two lines, sublines at most two (use \n); the script stops otherwise.
// Crop is in fractions of the screenshot, the callout centre in fractions of the canvas (from the top left).
import AppKit

struct Callout: Decodable { let crop: [Double]; let scale: Double; let center: [Double] }
struct Feature: Decodable { let symbol: String; let title: String; let detail: String }
struct Slide: Decodable {
    let name: String
    let headline: String
    let subline: String?
    let screenshot: String?
    let features: [Feature]?
    let layout: String?
    let callout: Callout?
}
struct Spec: Decodable { let width: Double; let height: Double; let icon: String?; let device: String?; let slides: [Slide] }

let args = CommandLine.arguments
let spec = try! JSONDecoder().decode(Spec.self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
let outFolder = URL(fileURLWithPath: args[2])
if args[2] != "--check" { try? FileManager.default.createDirectory(at: outFolder, withIntermediateDirectories: true) }
let (W, H) = (spec.width, spec.height)
/// "iphone" (default), "ipad" or "mac". The iPad is drawn large and runs off the bottom edge, because the dashboard
/// leaves the lower part of its screen empty in portrait. The Mac (landscape canvas) shows the captured window
/// below the text, without a bezel and without the icon; its benefits are laid out in two columns.
let isPad = spec.device == "ipad", isMac = spec.device == "mac"
// All measures are designed for the 6.9" iPhone canvas; on the iPad text is relatively smaller (wider canvas).
let u = isPad ? 1.25 : isMac ? 1.05 : W / 1320

func color(_ hex: UInt32, _ alpha: Double = 1) -> NSColor {
    NSColor(srgbRed: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, alpha: alpha)
}
let navy = color(0x17274F), water = color(0x1F7AB8), ink = color(0x0B1224)

/// Rect from top-left coordinates.
func rect(x: Double, top: Double, w: Double, h: Double) -> NSRect { NSRect(x: x, y: H - top - h, width: w, height: h) }

func background() {
    NSGradient(colors: [color(0x101C3C), navy, color(0x1A3D6B), water])!.draw(in: NSRect(x: 0, y: 0, width: W, height: H), angle: -80)
    // A soft glow behind the phone.
    let glow = NSGradient(colors: [color(0x5FB4F0, 0.35), color(0x5FB4F0, 0)])!
    glow.draw(fromCenter: NSPoint(x: W / 2, y: H * 0.42), radius: 0, toCenter: NSPoint(x: W / 2, y: H * 0.42), radius: W * 0.75, options: [])
    func wave(y: Double, amplitude: Double, length: Double, phase: Double, alpha: Double) {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: 0, y: 0))
        var x = 0.0
        while x <= W + 4 {
            path.line(to: NSPoint(x: x, y: y + amplitude * sin((x / length + phase) * 2 * .pi)))
            x += 4
        }
        path.line(to: NSPoint(x: W, y: 0))
        path.close()
        NSColor.white.withAlphaComponent(alpha).setFill()
        path.fill()
    }
    wave(y: H * 0.30, amplitude: 34 * u, length: 900 * u, phase: 0.1, alpha: 0.045)
    wave(y: H * 0.20, amplitude: 28 * u, length: 760 * u, phase: 0.55, alpha: 0.05)
    wave(y: H * 0.10, amplitude: 22 * u, length: 640 * u, phase: 0.3, alpha: 0.06)
}

/// Draws centred, wrapped text; returns the bottom (from the top).
/// Number of lines `string` takes in `maxWidth`, measured against the height of a single line.
func lineCount(_ attributed: NSAttributedString, maxWidth: Double) -> Int {
    let single = NSAttributedString(string: "Xg", attributes: attributed.attributes(at: 0, effectiveRange: nil))
        .boundingRect(with: NSSize(width: 10_000, height: 10_000), options: [.usesLineFragmentOrigin, .usesFontLeading]).height
    let all = attributed.boundingRect(with: NSSize(width: maxWidth, height: 10_000), options: [.usesLineFragmentOrigin, .usesFontLeading]).height
    return Int((all / single).rounded())
}

/// Every slide in every language: headline exactly two lines, subline at most two (user rule, 2026-12-03).
func check(_ slide: String, _ what: String, _ string: String, lines: Int, allowed: ClosedRange<Int>) {
    guard !allowed.contains(lines) else { return }
    FileHandle.standardError.write(Data("\(slide): \(what) has \(lines) lines, allowed \(allowed): \(string.debugDescription)\n".utf8))
    exit(1)
}

func lines(_ string: String, size: Double, weight: NSFont.Weight, kern: Double, maxWidth: Double) -> Int {
    lineCount(NSAttributedString(string: string, attributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .kern: kern]),
              maxWidth: maxWidth)
}

/// Text sizes shrink per language, equally on all slides, until every headline fits in two lines and every subline
/// in at most two (long words in some languages); never below 70 %.
var headlineFit = 1.0, sublineFit = 1.0
func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("\(CommandLine.arguments[1]): \(message)\n".utf8))
    exit(1)
}

func fitTextSizes() {
    // All Mac windows have the same size; without screenshots (--check) the window's aspect ratio is assumed.
    let macShot = spec.slides.compactMap { $0.screenshot }.first.flatMap { NSImage(contentsOfFile: $0) }
        ?? NSImage(size: NSSize(width: 2360, height: 2040))
    func widths(_ slide: Slide) -> (headline: Double, subline: Double, headlineSize: Double, sublineSize: Double) {
        if isMac, slide.features == nil, slide.screenshot != nil {
            let w = macColumnWidth(macShot)
            return (w, w, 94 * u, 46 * u)
        }
        return (W - 140 * u, W - 200 * u, 118 * u, 50 * u)
    }
    func fits(_ f: Double, headline: Bool) -> Bool {
        spec.slides.allSatisfy { slide in
            let m = widths(slide)
            if headline {
                return lines(slide.headline, size: m.headlineSize * f, weight: .bold, kern: -2 * u, maxWidth: m.headline) == 2
            }
            guard let subline = slide.subline else { return true }
            return lines(subline, size: m.sublineSize * f, weight: .medium, kern: 0, maxWidth: m.subline) <= 2
        }
    }
    let steps = Array(stride(from: 1.0, through: 0.7, by: -0.02))
    guard let h = steps.first(where: { fits($0, headline: true) }) else { fail("headlines do not fit in two lines at 70 %") }
    guard let s = steps.first(where: { fits($0, headline: false) }) else { fail("sublines do not fit in two lines at 70 %") }
    (headlineFit, sublineFit) = (h, s)
    if headlineFit < 1 || sublineFit < 1 { print("text sizes: headline \(headlineFit), subline \(sublineFit)") }
}

func text(_ string: String, size: Double, weight: NSFont.Weight, color c: NSColor, top: Double, maxWidth: Double,
          kern: Double = 0, lineHeight: Double = 1.05, slide: String = "", rule: (String, ClosedRange<Int>)? = nil,
          left: Double? = nil, measureOnly: Bool = false) -> Double {
    let style = NSMutableParagraphStyle()
    style.alignment = left == nil ? .center : .left
    style.lineHeightMultiple = lineHeight
    style.lineBreakMode = .byWordWrapping
    let attributed = NSAttributedString(string: string, attributes: [
        .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: c, .kern: kern, .paragraphStyle: style,
    ])
    if let (what, allowed) = rule { check(slide, what, string, lines: lineCount(attributed, maxWidth: maxWidth), allowed: allowed) }
    let bounds = attributed.boundingRect(with: NSSize(width: maxWidth, height: 10_000), options: [.usesLineFragmentOrigin, .usesFontLeading])
    if measureOnly { return top + ceil(bounds.height) }
    attributed.draw(with: rect(x: left ?? (W - maxWidth) / 2, top: top, w: maxWidth, h: ceil(bounds.height)), options: [.usesLineFragmentOrigin, .usesFontLeading])
    return top + ceil(bounds.height)
}

func shadow(_ alpha: Double, blur: Double, y: Double) {
    let s = NSShadow()
    s.shadowColor = NSColor.black.withAlphaComponent(alpha)
    s.shadowBlurRadius = blur
    s.shadowOffset = NSSize(width: 0, height: -y)
    s.set()
}

/// The phone: screenshot in a dark bezel with rounded corners, like an iPhone 18 Pro Max.
func phone(_ image: NSImage, x: Double, top: Double, width w: Double) -> NSRect {
    let h = w * image.size.height / image.size.width
    let screen = rect(x: x, top: top, w: w, h: h)
    let radius = w * (isPad ? 0.04 : 0.125), border = 22 * u
    NSGraphicsContext.saveGraphicsState()
    shadow(0.5, blur: 90 * u, y: 40 * u)
    ink.setFill()
    NSBezierPath(roundedRect: screen.insetBy(dx: -border, dy: -border), xRadius: radius + border, yRadius: radius + border).fill()
    NSGraphicsContext.restoreGraphicsState()
    // Thin metal edge.
    color(0x5A6B8C, 0.9).setStroke()
    let edge = NSBezierPath(roundedRect: screen.insetBy(dx: -border, dy: -border), xRadius: radius + border, yRadius: radius + border)
    edge.lineWidth = 4 * u
    edge.stroke()
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: screen, xRadius: radius, yRadius: radius).addClip()
    image.draw(in: screen)
    NSGraphicsContext.restoreGraphicsState()
    // The Dynamic Island on every iPhone, like on the real device; the simulator captures it only sometimes.
    if !isPad {
        let island = rect(x: screen.midX - screen.width * 0.1085, top: H - screen.maxY + screen.height * 0.0143,
                          w: screen.width * 0.217, h: screen.height * 0.0390)
        ink.setFill()
        NSBezierPath(roundedRect: island, xRadius: island.height / 2, yRadius: island.height / 2).fill()
    }
    return screen
}

/// The Mac window as captured (rounded corners, transparent outside), with a shadow, at the right edge and
/// vertically centered. Returns its left edge.
func windowX(_ image: NSImage) -> Double { W - 110 * u - (H - 2 * 150 * u) * image.size.width / image.size.height }
func macColumnWidth(_ image: NSImage) -> Double { windowX(image) - 120 * u - 90 * u }

func window(_ image: NSImage) -> Double {
    let h = H - 2 * 150 * u, w = h * image.size.width / image.size.height
    let x = windowX(image)
    NSGraphicsContext.saveGraphicsState()
    shadow(0.55, blur: 80 * u, y: 30 * u)
    image.draw(in: rect(x: x, top: (H - h) / 2, w: w, h: h))
    NSGraphicsContext.restoreGraphicsState()
    return x
}

/// Mac slides with a window: icon (hero only), headline and subline left-aligned in the column left of the
/// window, vertically centered.
func macSide(_ slide: Slide, _ shot: NSImage) {
    _ = window(shot)
    let left = 120 * u, width = macColumnWidth(shot)
    let iconSize = 200 * u, hasIcon = slide.layout == "hero"
    func layout(draw: Bool, from top: Double) -> Double {
        var y = top
        if hasIcon, let iconPath = spec.icon, let icon = NSImage(contentsOfFile: iconPath) {
            if draw {
                NSGraphicsContext.saveGraphicsState()
                shadow(0.4, blur: 50 * u, y: 20 * u)
                icon.draw(in: rect(x: left - 12 * u, top: y, w: iconSize, h: iconSize))
                NSGraphicsContext.restoreGraphicsState()
            }
            y += iconSize + 50 * u
        }
        y = text(slide.headline, size: 94 * u * headlineFit, weight: .bold, color: .white, top: y, maxWidth: width, kern: -2 * u,
                 lineHeight: 0.98, slide: slide.name, rule: ("headline", 2...2), left: left, measureOnly: !draw)
        if let subline = slide.subline {
            y = text(subline, size: 46 * u * sublineFit, weight: .medium, color: color(0xCFE3F7), top: y + 34 * u, maxWidth: width,
                     lineHeight: 1.12, slide: slide.name, rule: ("subline", 1...2), left: left, measureOnly: !draw)
        }
        return y
    }
    let height = layout(draw: false, from: 0)
    _ = layout(draw: true, from: (H - height) / 2)
}

/// An enlarged piece of the screenshot that floats above the phone.
func callout(_ image: NSImage, _ c: Callout, screen: NSRect) {
    let cw = c.crop[2] * screen.width * c.scale, ch = c.crop[3] * screen.height * c.scale
    let target = NSRect(x: c.center[0] * W - cw / 2, y: H - c.center[1] * H - ch / 2, width: cw, height: ch)
    let source = NSRect(x: c.crop[0] * image.size.width, y: (1 - c.crop[1] - c.crop[3]) * image.size.height,
                        width: c.crop[2] * image.size.width, height: c.crop[3] * image.size.height)
    let radius = 56 * u * c.scale
    NSGraphicsContext.saveGraphicsState()
    shadow(0.55, blur: 80 * u, y: 36 * u)
    ink.setFill()
    NSBezierPath(roundedRect: target, xRadius: radius, yRadius: radius).fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: target, xRadius: radius, yRadius: radius).addClip()
    image.draw(in: target, from: source, operation: .sourceOver, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
    NSColor.white.withAlphaComponent(0.25).setStroke()
    let edge = NSBezierPath(roundedRect: target.insetBy(dx: 1.5 * u, dy: 1.5 * u), xRadius: radius, yRadius: radius)
    edge.lineWidth = 3 * u
    edge.stroke()
}

/// A list of benefits with SF Symbols in glass rows, for slides without a screenshot.
func features(_ items: [Feature], top start: Double) {
    // Rows shrink if all of them would not fit above the bottom margin (the iPad canvas is relatively lower).
    let columns = isMac ? 2 : 1, rows = (items.count + columns - 1) / columns
    let gap = 36 * u, margin = (isMac ? 200 : 90) * u
    let w = (W - 2 * margin - Double(columns - 1) * gap) / Double(columns)
    let rowHeight = min(250 * u, (H - start - 110 * u) / Double(rows) - gap)
    for (index, item) in items.enumerated() {
        let x = margin + Double(index % columns) * (w + gap), top = start + Double(index / columns) * (rowHeight + gap)
        let row = rect(x: x, top: top, w: w, h: rowHeight)
        NSGraphicsContext.saveGraphicsState()
        shadow(0.3, blur: 50 * u, y: 20 * u)
        NSColor.white.withAlphaComponent(0.09).setFill()
        NSBezierPath(roundedRect: row, xRadius: 64 * u, yRadius: 64 * u).fill()
        NSGraphicsContext.restoreGraphicsState()
        NSColor.white.withAlphaComponent(0.16).setStroke()
        let edge = NSBezierPath(roundedRect: row.insetBy(dx: 1.5 * u, dy: 1.5 * u), xRadius: 64 * u, yRadius: 64 * u)
        edge.lineWidth = 3 * u
        edge.stroke()
        // Symbol in a circle.
        let circle = rect(x: x + 50 * u, top: top + (rowHeight - 150 * u) / 2, w: 150 * u, h: 150 * u)
        color(0x5FB4F0, 0.22).setFill()
        NSBezierPath(ovalIn: circle).fill()
        let config = NSImage.SymbolConfiguration(pointSize: 70 * u, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color(0xBFE3FF)]))
        if let symbol = NSImage(systemSymbolName: item.symbol, accessibilityDescription: nil)?.withSymbolConfiguration(config) {
            let size = symbol.size
            symbol.draw(in: NSRect(x: circle.midX - size.width / 2, y: circle.midY - size.height / 2, width: size.width, height: size.height))
        } else { fatalError("unknown symbol \(item.symbol)") }
        let textX = circle.maxX + 44 * u, textW = row.maxX - textX - 40 * u
        let title = NSAttributedString(string: item.title, attributes: [.font: NSFont.systemFont(ofSize: 58 * u, weight: .bold), .foregroundColor: NSColor.white])
        let detail = NSAttributedString(string: item.detail, attributes: [.font: NSFont.systemFont(ofSize: 40 * u, weight: .medium), .foregroundColor: color(0xCFE3F7)])
        let th = title.boundingRect(with: NSSize(width: textW, height: 1000), options: [.usesLineFragmentOrigin]).height
        let dh = detail.boundingRect(with: NSSize(width: textW, height: 1000), options: [.usesLineFragmentOrigin]).height
        let textTop = top + (rowHeight - th - dh - 10 * u) / 2
        title.draw(with: rect(x: textX, top: textTop, w: textW, h: th), options: [.usesLineFragmentOrigin])
        detail.draw(with: rect(x: textX, top: textTop + th + 10 * u, w: textW, h: dh), options: [.usesLineFragmentOrigin])
    }
}

fitTextSizes()
// --check: only fit the text sizes (and fail if impossible), render nothing.
if args[2] == "--check" { print("\(args[1]): headline \(headlineFit), subline \(sublineFit)"); exit(0) }
for slide in spec.slides {
    // RGB without alpha: App Store Connect wants flattened images.
    let cg = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(cgContext: cg, flipped: false)
    NSGraphicsContext.current = context
    context.imageInterpolation = .high
    background()

    var top = 190 * u
    if isMac { top = 120 * u }
    if slide.layout == "hero", !isMac, let iconPath = spec.icon, let icon = NSImage(contentsOfFile: iconPath) {
        let size = 230 * u
        NSGraphicsContext.saveGraphicsState()
        shadow(0.4, blur: 50 * u, y: 20 * u)
        icon.draw(in: rect(x: (W - size) / 2, top: 150 * u, w: size, h: size))
        NSGraphicsContext.restoreGraphicsState()
        top = 150 * u + size + 50 * u
    }
    if isMac, slide.features == nil, let path = slide.screenshot {
        guard let shot = NSImage(contentsOfFile: path) else { fatalError("missing \(path)") }
        macSide(slide, shot)
        NSGraphicsContext.restoreGraphicsState()
        let url = outFolder.appendingPathComponent("\(slide.name).png")
        try! NSBitmapImageRep(cgImage: cg.makeImage()!).representation(using: .png, properties: [:])!.write(to: url)
        print(url.path)
        continue
    }
    top = text(slide.headline, size: 118 * u * headlineFit, weight: .bold, color: .white, top: top, maxWidth: W - 140 * u, kern: -2 * u, lineHeight: 0.98,
               slide: slide.name, rule: ("headline", 2...2))
    if let subline = slide.subline {
        top = text(subline, size: 50 * u * sublineFit, weight: .medium, color: color(0xCFE3F7), top: top + 34 * u, maxWidth: W - 200 * u, lineHeight: 1.12,
                   slide: slide.name, rule: ("subline", 1...2))
    }
    if let items = slide.features {
        features(items, top: top + 130 * u)
    } else if let path = slide.screenshot {
        guard let shot = NSImage(contentsOfFile: path) else { fatalError("missing \(path)") }
        let phoneTop = max(top + 90 * u, (isPad ? 640 : 760) * u)
        // The hero phone may run off the bottom edge; all others fit with a margin below (user request).
        let bottomMargin = 110 * u, border = 22 * u
        let fitWidth = (H - phoneTop - bottomMargin - border) * shot.size.width / shot.size.height
        let phoneWidth = isPad ? W - 2 * 130 * u : slide.layout == "hero" ? 960 * u : min(960 * u, fitWidth)
        let screen = phone(shot, x: (W - phoneWidth) / 2, top: phoneTop, width: phoneWidth)
        if let c = slide.callout { callout(shot, c, screen: screen) }
    }

    NSGraphicsContext.restoreGraphicsState()
    let url = outFolder.appendingPathComponent("\(slide.name).png")
    try! NSBitmapImageRep(cgImage: cg.makeImage()!).representation(using: .png, properties: [:])!.write(to: url)
    print(url.path)
}
