import AppKit
import Foundation
let image = NSImage(size: NSSize(width: 1024, height: 1024))
image.lockFocus()
NSColor(calibratedRed: 0.17, green: 0.38, blue: 0.78, alpha: 1).setFill()
NSBezierPath(roundedRect: NSRect(x: 48, y: 48, width: 928, height: 928), xRadius: 200, yRadius: 200).fill()
for row in 0..<3 {
    for col in 0..<3 {
        let rect = NSRect(x: 180 + col * 224, y: 180 + row * 224, width: 210, height: 210)
        NSColor(calibratedWhite: row == 2 || col == 0 ? 0.96 : 0.85, alpha: 1).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 24, yRadius: 24).fill()
        if row == 1 && col == 1 {
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 144, weight: .bold), .foregroundColor: NSColor.systemBlue]
            ("1" as NSString).draw(at: NSPoint(x: rect.minX + 60, y: rect.minY + 20), withAttributes: attrs)
        }
        if row == 0 && col == 2 {
            NSColor.darkGray.setStroke()
            let pole = NSBezierPath();pole.lineWidth = 9; pole.move(to:NSPoint(x:rect.minX+82,y:rect.minY+45));pole.line(to:NSPoint(x:rect.minX+82,y:rect.minY+168));pole.stroke()
            NSColor.systemRed.setFill()
            let flag=NSBezierPath();flag.move(to:NSPoint(x:rect.minX+85,y:rect.minY+168));flag.line(to:NSPoint(x:rect.minX+166,y:rect.minY+138));flag.line(to:NSPoint(x:rect.minX+85,y:rect.minY+110));flag.close();flag.fill()
        }
    }
}
image.unlockFocus()
let bitmap = NSBitmapImageRep(data: image.tiffRepresentation!)!
try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "App/Icon.png"))
