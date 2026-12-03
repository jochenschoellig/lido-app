// Helper for app_store_screenshots.sh on the Mac.
// `swift mac_window.swift id <pid>` prints the window number of that app's largest window;
// `swift mac_window.swift active <png>` prints "active" if the captured window has colored traffic lights.
import AppKit

let args = CommandLine.arguments
if args.count > 2, args[1] == "active" {
    let rep = NSBitmapImageRep(data: try! Data(contentsOf: URL(fileURLWithPath: args[2])))!
    var red = false
    for x in 0..<160 { for y in 0..<120 {
        if let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), c.redComponent > 0.85, c.greenComponent < 0.45,
           c.blueComponent < 0.45 { red = true }
    } }
    print(red ? "active" : "inactive")
} else {
    let windows = (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as! [[String: Any]])
        .filter { ($0["kCGWindowOwnerPID"] as? Int).map(String.init) == args.dropFirst(2).first
            && ($0["kCGWindowLayer"] as? Int) == 0 }
    func width(_ w: [String: Any]) -> Double { (w["kCGWindowBounds"] as! [String: Any])["Width"] as! Double }
    if let largest = windows.max(by: { width($0) < width($1) }) { print(largest["kCGWindowNumber"]!) }
}
