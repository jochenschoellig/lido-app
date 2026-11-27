// Renders frames of a screen recording into one contact sheet, to check animations frame by frame.
// Record: xcrun simctl io <UDID> recordVideo --codec h264 --force rec.mov  (stop with Ctrl-C / kill -INT)
// Usage:  swift tools/video_frames.swift <video> <out.png> <start s> <end s> <step s> [columns] [crop x,y,w,h]
// The optional crop is in fractions of the frame (0–1, origin top left), e.g. 0,0.1,0.6,0.3 to zoom into a tile.
import AVFoundation
import AppKit
let a = CommandLine.arguments
let asset = AVURLAsset(url: URL(fileURLWithPath: a[1]))
let gen = AVAssetImageGenerator(asset: asset)
gen.appliesPreferredTrackTransform = true
gen.requestedTimeToleranceBefore = .zero; gen.requestedTimeToleranceAfter = .zero
let crop = a.count > 7 ? a[7].split(separator: ",").compactMap { Double($0) } : []
gen.maximumSize = crop.count == 4 ? .zero : CGSize(width: 300, height: 650)
let start = Double(a[3])!, end = Double(a[4])!, step = Double(a[5])!
let cols = a.count > 6 ? Int(a[6])! : 8
var images: [(Double, CGImage)] = []
var t = start
while t <= end + 0.0001 {
    if var img = try? gen.copyCGImage(at: CMTime(seconds: t, preferredTimescale: 600), actualTime: nil) {
        if crop.count == 4, let cropped = img.cropping(to: CGRect(
            x: crop[0] * Double(img.width), y: crop[1] * Double(img.height),
            width: crop[2] * Double(img.width), height: crop[3] * Double(img.height))) { img = cropped }
        images.append((t, img))
    }
    t += step
}
guard let first = images.first?.1 else { print("no frames"); exit(1) }
let w = first.width, h = first.height, rows = (images.count + cols - 1) / cols
let ctx = CGContext(data: nil, width: w * cols, height: (h + 24) * rows, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.setFillColor(.white); ctx.fill(CGRect(x: 0, y: 0, width: w * cols, height: (h + 24) * rows))
for (i, (time, img)) in images.enumerated() {
    let x = (i % cols) * w, y = (rows - 1 - i / cols) * (h + 24)
    ctx.draw(img, in: CGRect(x: x, y: y, width: w, height: h))
    let ns = NSGraphicsContext(cgContext: ctx, flipped: false); NSGraphicsContext.current = ns
    NSString(string: String(format: "%.2f", time)).draw(at: CGPoint(x: x + 4, y: y + h + 4), withAttributes: [.font: NSFont.systemFont(ofSize: 16)])
}
let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[2]))
print("frames:", images.count, "duration:", CMTimeGetSeconds(asset.duration))
