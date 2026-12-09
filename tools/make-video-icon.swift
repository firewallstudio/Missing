// Missing Video simgesini çizer (yazı yok): Missing simgesinin koyu gövdesi, ortada film karesi (üstte ve altta
// delikler), karenin içinde Missing yaprağı ve küçük oynat üçgeni.
// Kullanım: tools/make-video-icon.sh (bu dosyayı derleyip çalıştırır, iconutil ile Resources/VideoAppIcon.icns yazar)
//   make-video-icon <Leaf@2x.png> <çıkış.iconset>
import AppKit

let args = CommandLine.arguments
guard args.count == 3 else {
    FileHandle.standardError.write("kullanım: make-video-icon <Leaf@2x.png> <çıkış.iconset>\n".data(using: .utf8)!)
    exit(1)
}
guard let leaf = NSImage(contentsOfFile: args[1]) else {
    FileHandle.standardError.write("yaprak okunamadı: \(args[1])\n".data(using: .utf8)!)
    exit(1)
}
let out = URL(fileURLWithPath: args[2])
try? FileManager.default.removeItem(at: out)
try! FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: a) }

/// 1024'lük ızgarada çizer, `px` piksele ölçekler
func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: px, height: px)
    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    ctx.imageInterpolation = .high
    let s = CGFloat(px) / 1024
    let t = NSAffineTransform()
    t.scale(by: s)
    t.concat()
    let small = px <= 64

    // Gövde: macOS ızgarası (824'lük kare, ~185 köşe), Missing simgesindeki gibi koyu
    let body = NSRect(x: 100, y: 100, width: 824, height: 824)
    let shape = NSBezierPath(roundedRect: body, xRadius: 185, yRadius: 185)
    NSGraphicsContext.saveGraphicsState()
    let drop = NSShadow()
    drop.shadowColor = NSColor.black.withAlphaComponent(0.35)
    drop.shadowBlurRadius = 20
    drop.shadowOffset = NSSize(width: 0, height: -8)
    drop.set()
    rgb(0.13, 0.13, 0.14).setFill()
    shape.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(colors: [rgb(0.20, 0.20, 0.21), rgb(0.12, 0.12, 0.13), rgb(0.08, 0.08, 0.09)],
               atLocations: [0, 0.5, 1], colorSpace: .sRGB)?.draw(in: shape, angle: -90)

    // Film karesi: yuvarlak köşeli şerit, üstte ve altta delikler
    let strip = NSRect(x: 168, y: 258, width: 688, height: 508)
    let stripPath = NSBezierPath(roundedRect: strip, xRadius: 64, yRadius: 64)
    NSGraphicsContext.saveGraphicsState()
    stripPath.addClip()
    NSGradient(colors: [rgb(0.30, 0.30, 0.32), rgb(0.22, 0.22, 0.24)])?.draw(in: strip, angle: -90)
    // Delikler
    let holeCount = small ? 5 : 7
    let holeW: CGFloat = small ? 64 : 50, holeH: CGFloat = small ? 40 : 34
    let gap = (strip.width - 2 * 44 - CGFloat(holeCount) * holeW) / CGFloat(holeCount - 1)
    for row in [strip.maxY - 34 - holeH / 2, strip.minY + 34 - holeH / 2] {
        for i in 0..<holeCount {
            let x = strip.minX + 44 + CGFloat(i) * (holeW + gap)
            let hole = NSBezierPath(roundedRect: NSRect(x: x, y: row, width: holeW, height: holeH), xRadius: 10, yRadius: 10)
            rgb(0.08, 0.08, 0.09).setFill()
            hole.fill()
        }
    }
    // Kare (görüntü alanı): koyu, içinde yaprak
    let frame = NSRect(x: strip.minX + 40, y: strip.minY + 84, width: strip.width - 80, height: strip.height - 168)
    let framePath = NSBezierPath(roundedRect: frame, xRadius: 26, yRadius: 26)
    NSGradient(colors: [rgb(0.10, 0.10, 0.11), rgb(0.05, 0.05, 0.06)])?.draw(in: framePath, angle: -90)
    NSGraphicsContext.restoreGraphicsState()

    // İnce kenar parlaması
    NSColor.white.withAlphaComponent(0.10).setStroke()
    stripPath.lineWidth = 3
    stripPath.stroke()

    // Yaprak: karenin içinde, kırmızı ışıltıyla
    NSGraphicsContext.saveGraphicsState()
    framePath.addClip()
    let glow = NSShadow()
    glow.shadowColor = rgb(1.0, 0.16, 0.22, 0.55)
    glow.shadowBlurRadius = 46
    glow.shadowOffset = .zero
    glow.set()
    let d: CGFloat = 430
    leaf.draw(in: NSRect(x: frame.midX - d / 2 - 30, y: frame.midY - d / 2, width: d, height: d),
              from: .zero, operation: .sourceOver, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()

    // Oynat üçgeni: karenin sağ altında, beyaz
    let c = NSPoint(x: frame.maxX - 112, y: frame.minY + 96)
    let r: CGFloat = small ? 74 : 62
    let tri = NSBezierPath()
    tri.move(to: NSPoint(x: c.x - r * 0.62, y: c.y + r))
    tri.line(to: NSPoint(x: c.x + r, y: c.y))
    tri.line(to: NSPoint(x: c.x - r * 0.62, y: c.y - r))
    tri.close()
    tri.lineJoinStyle = .round
    tri.lineWidth = 18
    NSGraphicsContext.saveGraphicsState()
    let sh = NSShadow()
    sh.shadowColor = NSColor.black.withAlphaComponent(0.5)
    sh.shadowBlurRadius = 14
    sh.shadowOffset = NSSize(width: 0, height: -4)
    sh.set()
    // Gölge bütün üçgene bir kez düşsün (çizginin gölgesi dolgunun üstüne düşmesin)
    let cg = NSGraphicsContext.current!.cgContext
    cg.beginTransparencyLayer(auxiliaryInfo: nil)
    NSColor.white.setFill()
    NSColor.white.setStroke()
    tri.fill()
    tri.stroke()
    cg.endTransparencyLayer()
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for (name, px) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128), ("128x128@2x", 256),
                   ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
    try! render(px).write(to: out.appendingPathComponent("icon_\(name).png"))
}
