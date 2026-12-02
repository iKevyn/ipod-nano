import AppKit
// Ícone: nano rosa (7ª geração) num squircle claro. Uso: swift tools/icon.swift <saida.iconset>
let out = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
func draw(_ px: Int) -> Data {
    let s = CGFloat(px)
    let img = NSImage(size: NSSize(width: s, height: s))
    img.lockFocus()
    let inset = s * 0.1
    let bg = NSBezierPath(roundedRect: NSRect(x: inset, y: inset, width: s - 2*inset, height: s - 2*inset),
                          xRadius: s * 0.18, yRadius: s * 0.18)
    NSColor(red: 1.0, green: 0.93, blue: 0.95, alpha: 1).setFill(); bg.fill()
    let w = s * 0.34, h = s * 0.66
    let body = NSRect(x: (s - w)/2, y: (s - h)/2, width: w, height: h)
    NSColor(red: 0.95, green: 0.45, blue: 0.64, alpha: 1).setFill()
    NSBezierPath(roundedRect: body, xRadius: w * 0.2, yRadius: w * 0.2).fill()
    let scr = NSRect(x: body.minX + w * 0.12, y: body.minY + h * 0.2, width: w * 0.76, height: h * 0.7)
    NSColor.white.setFill()
    NSBezierPath(roundedRect: scr, xRadius: w * 0.06, yRadius: w * 0.06).fill()
    let d = w * 0.18
    let home = NSBezierPath(ovalIn: NSRect(x: body.midX - d/2, y: body.minY + h * 0.05, width: d, height: d))
    home.lineWidth = max(1, s * 0.008); NSColor.white.setStroke(); home.stroke()
    img.unlockFocus()
    let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
    return rep.representation(using: .png, properties: [:])!
}
for (n, px) in [("16x16",16),("16x16@2x",32),("32x32",32),("32x32@2x",64),("128x128",128),("128x128@2x",256),("256x256",256),("256x256@2x",512),("512x512",512),("512x512@2x",1024)] {
    try! draw(px).write(to: URL(fileURLWithPath: "\(out)/icon_\(n).png"))
}
