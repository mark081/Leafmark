// Run with "swift Icon/DrawIcon.swift" in the Leafmark project directory.
import AppKit

private let directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
private let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

private func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: sRGB, components: [
        CGFloat(hex >> 16 & 255) / 255,
        CGFloat(hex >> 8 & 255) / 255,
        CGFloat(hex & 255) / 255, alpha
    ])!
}

// Artwork uses a 1024-point grid with its origin at the top left.
private func icon(size: Int) throws -> Data {
    let scale = CGFloat(size) / 1024
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                        bytesPerRow: 0, space: sRGB,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.translateBy(x: 0, y: CGFloat(size))
    ctx.scaleBy(x: scale, y: -scale)

    func group(_ draw: () -> Void) {
        ctx.saveGState()
        draw()
        ctx.restoreGState()
    }

    func fill(_ path: CGPath, _ ink: CGColor) {
        ctx.addPath(path)
        ctx.setFillColor(ink)
        ctx.fillPath()
    }

    func stroke(_ path: CGPath, _ ink: CGColor, _ width: CGFloat) {
        ctx.addPath(path)
        ctx.setStrokeColor(ink)
        ctx.setLineWidth(width)
        ctx.strokePath()
    }

    func shadow(_ path: CGPath, _ ink: CGColor, dx: CGFloat = 0, dy: CGFloat, blur: CGFloat) {
        group {
            ctx.setShadow(offset: CGSize(width: dx * scale, height: -dy * scale),
                          blur: blur * scale, color: ink)
            fill(path, ink.copy(alpha: 1)!)
        }
    }

    func shade(_ path: CGPath, from: CGPoint, to: CGPoint, _ inks: [CGColor]) {
        let gradient = CGGradient(colorsSpace: sRGB, colors: inks as CFArray, locations: nil)!
        group {
            ctx.addPath(path)
            ctx.clip()
            ctx.drawLinearGradient(gradient, start: from, end: to,
                                   options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
    }

    // Continuous shoulders keep the shape round in the Dock and in Finder.
    let tile = CGMutablePath()
    tile.move(to: CGPoint(x: 390, y: 100))
    tile.addLine(to: CGPoint(x: 634, y: 100))
    tile.addCurve(to: CGPoint(x: 862, y: 162), control1: CGPoint(x: 796, y: 100), control2: CGPoint(x: 825, y: 125))
    tile.addCurve(to: CGPoint(x: 924, y: 390), control1: CGPoint(x: 899, y: 199), control2: CGPoint(x: 924, y: 228))
    tile.addLine(to: CGPoint(x: 924, y: 634))
    tile.addCurve(to: CGPoint(x: 862, y: 862), control1: CGPoint(x: 924, y: 796), control2: CGPoint(x: 899, y: 825))
    tile.addCurve(to: CGPoint(x: 634, y: 924), control1: CGPoint(x: 825, y: 899), control2: CGPoint(x: 796, y: 924))
    tile.addLine(to: CGPoint(x: 390, y: 924))
    tile.addCurve(to: CGPoint(x: 162, y: 862), control1: CGPoint(x: 228, y: 924), control2: CGPoint(x: 199, y: 899))
    tile.addCurve(to: CGPoint(x: 100, y: 634), control1: CGPoint(x: 125, y: 825), control2: CGPoint(x: 100, y: 796))
    tile.addLine(to: CGPoint(x: 100, y: 390))
    tile.addCurve(to: CGPoint(x: 162, y: 162), control1: CGPoint(x: 100, y: 228), control2: CGPoint(x: 125, y: 199))
    tile.addCurve(to: CGPoint(x: 390, y: 100), control1: CGPoint(x: 199, y: 125), control2: CGPoint(x: 228, y: 100))
    tile.closeSubpath()
    shadow(tile, color(0x001716, 0.32), dy: 15, blur: 24)
    shade(tile, from: CGPoint(x: 290, y: 100), to: CGPoint(x: 610, y: 930),
          [color(0x35AF91), color(0x097965), color(0x06463F)])
    group {
        ctx.addPath(tile)
        ctx.clip()
        let highlight = CGGradient(colorsSpace: sRGB,
                                   colors: [color(0xACFFE4, 0.36), color(0x8FFFCD, 0)] as CFArray,
                                   locations: nil)!
        let center = CGPoint(x: 162, y: 124)
        ctx.drawRadialGradient(highlight, startCenter: center, startRadius: 0,
                               endCenter: center, endRadius: 610, options: [])
        stroke(tile, color(0xA0FFE2, 0.34), 9)
    }

    if size > 32 {
        group {
            ctx.translateBy(x: 512, y: 512)
            ctx.rotate(by: -12 * .pi / 180)
            ctx.translateBy(x: -536, y: -500)
            let under = CGPath(roundedRect: CGRect(x: 278, y: 228, width: 468, height: 568),
                               cornerWidth: 47, cornerHeight: 47, transform: nil)
            shadow(under, color(0x002923, 0.42), dy: 18, blur: 36)
            shade(under, from: CGPoint(x: 310, y: 220), to: CGPoint(x: 610, y: 780),
                  [color(0xCBF3E6), color(0x7FD2B9), color(0x61BCA4)])
            stroke(under, color(0xE1FFF5, 0.60), 2)
        }
    }

    let page = CGMutablePath()
    page.move(to: CGPoint(x: 326, y: 220))
    page.addLine(to: CGPoint(x: 599, y: 220))
    page.addQuadCurve(to: CGPoint(x: 631, y: 234), control: CGPoint(x: 618, y: 220))
    page.addLine(to: CGPoint(x: 734, y: 337))
    page.addQuadCurve(to: CGPoint(x: 748, y: 369), control: CGPoint(x: 748, y: 350))
    page.addLine(to: CGPoint(x: 748, y: 749))
    page.addQuadCurve(to: CGPoint(x: 698, y: 799), control: CGPoint(x: 748, y: 799))
    page.addLine(to: CGPoint(x: 326, y: 799))
    page.addQuadCurve(to: CGPoint(x: 276, y: 749), control: CGPoint(x: 276, y: 799))
    page.addLine(to: CGPoint(x: 276, y: 270))
    page.addQuadCurve(to: CGPoint(x: 326, y: 220), control: CGPoint(x: 276, y: 220))
    page.closeSubpath()
    shadow(page, color(0x002A21, 0.52), dx: 6, dy: 22, blur: 35)
    shadow(page, color(0x003629, 0.24), dy: 5, blur: 8)
    shade(page, from: CGPoint(x: 388, y: 218), to: CGPoint(x: 604, y: 798),
          [color(0xFFFFFF), color(0xFBFEFD), color(0xE4F1EC)])

    let fold = CGMutablePath()
    fold.move(to: CGPoint(x: 604, y: 220))
    fold.addQuadCurve(to: CGPoint(x: 631, y: 234), control: CGPoint(x: 619, y: 220))
    fold.addLine(to: CGPoint(x: 734, y: 337))
    fold.addQuadCurve(to: CGPoint(x: 748, y: 364), control: CGPoint(x: 748, y: 350))
    fold.addQuadCurve(to: CGPoint(x: 725, y: 350), control: CGPoint(x: 745, y: 350))
    fold.addLine(to: CGPoint(x: 660, y: 350))
    fold.addQuadCurve(to: CGPoint(x: 618, y: 308), control: CGPoint(x: 618, y: 350))
    fold.addLine(to: CGPoint(x: 618, y: 243))
    fold.addQuadCurve(to: CGPoint(x: 604, y: 220), control: CGPoint(x: 618, y: 223))
    fold.closeSubpath()
    group {
        ctx.addPath(page)
        ctx.clip()
        shadow(fold, color(0x194C3D, 0.24), dx: -5, dy: 9, blur: 16)
        shade(fold, from: CGPoint(x: 645, y: 336), to: CGPoint(x: 693, y: 288),
              [color(0xF6FFFB), color(0xD8E8E4), color(0xA2C2B9)])
    }

    // The swept negative space is both the midrib and the tip of a pen.
    let leaf = CGMutablePath()
    leaf.move(to: CGPoint(x: 356, y: 695))
    leaf.addCurve(to: CGPoint(x: 578, y: 479), control1: CGPoint(x: 380, y: 595), control2: CGPoint(x: 523, y: 544))
    leaf.addCurve(to: CGPoint(x: 382, y: 592), control1: CGPoint(x: 486, y: 539), control2: CGPoint(x: 439, y: 526))
    leaf.addCurve(to: CGPoint(x: 632, y: 381), control1: CGPoint(x: 335, y: 415), control2: CGPoint(x: 528, y: 440))
    leaf.addCurve(to: CGPoint(x: 440, y: 644), control1: CGPoint(x: 675, y: 543), control2: CGPoint(x: 615, y: 661))
    leaf.addQuadCurve(to: CGPoint(x: 382, y: 702), control: CGPoint(x: 403, y: 668))
    leaf.addQuadCurve(to: CGPoint(x: 356, y: 695), control: CGPoint(x: 363, y: 716))
    leaf.closeSubpath()
    shade(leaf, from: CGPoint(x: 430, y: 405), to: CGPoint(x: 545, y: 665),
          [color(0x52C681), color(0x0A9768), color(0x006356)])

    let bitmap = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    return bitmap.representation(using: .png, properties: [:])!
}

private func buildIcon() throws -> Int32 {
    let fm = FileManager.default
    let temp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let set = temp.appendingPathComponent("Leafmark.iconset")
    try fm.createDirectory(at: set, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: temp) }
    for size in [16, 32, 128, 256, 512] {
        for retina in [false, true] {
            let suffix = retina ? "@2x" : ""
            let name = "icon_\(size)x\(size)\(suffix).png"
            let data = try icon(size: size * (retina ? 2 : 1))
            try data.write(to: set.appendingPathComponent(name))
            if size == 512 && !retina {
                try data.write(to: directory.appendingPathComponent("Leafmark.png"))
            }
        }
    }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
    process.arguments = ["-c", "icns", "-o", directory.appendingPathComponent("Leafmark.icns").path, set.path]
    try process.run()
    process.waitUntilExit()
    return process.terminationStatus
}

exit(try buildIcon())
