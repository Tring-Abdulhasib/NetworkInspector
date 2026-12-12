// Draws the Network Inspector app icon: a police cap in black, white and red on a macOS rounded square.
// Usage: swift Scripts/make-icon.swift <output.png> [size]
// Scripts/build-icon.sh renders all macOS sizes into NetworkInspector/Assets.xcassets/AppIcon.appiconset.
import AppKit

let arguments = CommandLine.arguments
let outputPath = arguments.count > 1 ? arguments[1] : "AppIcon.png"
let pixels = arguments.count > 2 ? Int(arguments[2]) ?? 1024 : 1024

// Palette
let ink = NSColor(srgbRed: 0.06, green: 0.06, blue: 0.07, alpha: 1)
let inkLight = NSColor(srgbRed: 0.17, green: 0.17, blue: 0.19, alpha: 1)
let paper = NSColor(srgbRed: 0.98, green: 0.98, blue: 0.97, alpha: 1)
let paperShade = NSColor(srgbRed: 0.80, green: 0.80, blue: 0.82, alpha: 1)
let signal = NSColor(srgbRed: 0.89, green: 0.11, blue: 0.14, alpha: 1)
let signalDark = NSColor(srgbRed: 0.62, green: 0.05, blue: 0.08, alpha: 1)

guard let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
) else { fatalError("Could not create the bitmap") }

NSGraphicsContext.saveGraphicsState()
let context = NSGraphicsContext(bitmapImageRep: bitmap)!
NSGraphicsContext.current = context
let cg = context.cgContext
// Draw in a 1024-point space with the origin at the top left, like a design tool.
cg.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
cg.translateBy(x: 0, y: 1024)
cg.scaleBy(x: 1, y: -1)

func gradient(_ colors: [NSColor], _ locations: [CGFloat]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors.map(\.cgColor) as CFArray, locations: locations)!
}

func fill(_ path: CGPath, with colors: [NSColor], from start: CGPoint, to end: CGPoint) {
    cg.saveGState()
    cg.addPath(path)
    cg.clip()
    cg.drawLinearGradient(gradient(colors, colors.count == 2 ? [0, 1] : [0, 0.5, 1]), start: start, end: end, options: [])
    cg.restoreGState()
}

// MARK: Background: Apple's icon grid (824 pt square, 100 pt margin), near-black with a soft red glow.

let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)
cg.saveGState()
cg.setShadow(offset: CGSize(width: 0, height: 10), blur: 28, color: NSColor.black.withAlphaComponent(0.45).cgColor)
cg.addPath(tilePath)
cg.setFillColor(ink.cgColor)
cg.fillPath()
cg.restoreGState()
fill(tilePath, with: [inkLight, ink], from: CGPoint(x: 512, y: 100), to: CGPoint(x: 512, y: 924))
cg.saveGState()
cg.addPath(tilePath)
cg.clip()
cg.drawRadialGradient(
    gradient([signal.withAlphaComponent(0.42), signal.withAlphaComponent(0)], [0, 1]),
    startCenter: CGPoint(x: 512, y: 470), startRadius: 0,
    endCenter: CGPoint(x: 512, y: 470), endRadius: 400, options: []
)
cg.restoreGState()
// Thin top highlight so the tile reads as a surface.
cg.saveGState()
cg.addPath(tilePath)
cg.setStrokeColor(NSColor.white.withAlphaComponent(0.08).cgColor)
cg.setLineWidth(4)
cg.strokePath()
cg.restoreGState()

// MARK: Cap geometry (front view)

let bandTop: CGFloat = 548
let bandBottom: CGFloat = 648
let bandLeft: CGFloat = 268
let bandRight: CGFloat = 756
let sag: CGFloat = 22 // the band and visor curve down at the middle

// Crown: a soft white top that flares wider than the band.
let crown = CGMutablePath()
crown.move(to: CGPoint(x: bandLeft, y: bandTop + 4))
crown.addCurve(to: CGPoint(x: 178, y: 372), control1: CGPoint(x: 236, y: 500), control2: CGPoint(x: 168, y: 430))
crown.addCurve(to: CGPoint(x: 846, y: 372), control1: CGPoint(x: 300, y: 250), control2: CGPoint(x: 724, y: 250))
crown.addCurve(to: CGPoint(x: bandRight, y: bandTop + 4), control1: CGPoint(x: 856, y: 430), control2: CGPoint(x: 788, y: 500))
crown.addQuadCurve(to: CGPoint(x: bandLeft, y: bandTop + 4), control: CGPoint(x: 512, y: bandTop + 4 + sag * 2))
crown.closeSubpath()

cg.saveGState()
cg.setShadow(offset: CGSize(width: 0, height: 14), blur: 30, color: NSColor.black.withAlphaComponent(0.55).cgColor)
cg.addPath(crown)
cg.setFillColor(paper.cgColor)
cg.fillPath()
cg.restoreGState()
fill(crown, with: [paper, paper, paperShade], from: CGPoint(x: 512, y: 290), to: CGPoint(x: 512, y: bandTop))
// Crown seam: a faint arc where the top meets the front.
cg.saveGState()
let seam = CGMutablePath()
seam.move(to: CGPoint(x: 214, y: 404))
seam.addCurve(to: CGPoint(x: 810, y: 404), control1: CGPoint(x: 360, y: 452), control2: CGPoint(x: 664, y: 452))
cg.addPath(seam)
cg.setStrokeColor(paperShade.withAlphaComponent(0.9).cgColor)
cg.setLineWidth(6)
cg.setLineCap(.round)
cg.strokePath()
cg.restoreGState()

// Band: two rows of black and white checks, curved with the cap.
func bandPath(top: CGFloat, bottom: CGFloat) -> CGPath {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: bandLeft, y: top))
    path.addQuadCurve(to: CGPoint(x: bandRight, y: top), control: CGPoint(x: 512, y: top + sag * 2))
    path.addLine(to: CGPoint(x: bandRight, y: bottom))
    path.addQuadCurve(to: CGPoint(x: bandLeft, y: bottom), control: CGPoint(x: 512, y: bottom + sag * 2))
    path.closeSubpath()
    return path
}
let band = bandPath(top: bandTop, bottom: bandBottom)
cg.saveGState()
cg.addPath(band)
cg.clip()
cg.setFillColor(paper.cgColor)
cg.fill(CGRect(x: bandLeft, y: bandTop - 10, width: bandRight - bandLeft, height: bandBottom - bandTop + 70))
let columns = 8
let checkWidth = (bandRight - bandLeft) / CGFloat(columns)
let rowHeight = (bandBottom - bandTop) / 2
// The band's edges are quadratic curves; each check's corners follow them, so the checks bend with the cap.
func edgeDrop(_ x: CGFloat) -> CGFloat {
    let t = (x - bandLeft) / (bandRight - bandLeft)
    return 2 * t * (1 - t) * (sag * 2)
}
cg.setFillColor(ink.cgColor)
for column in 0..<columns {
    for row in 0..<2 where (column + row) % 2 == 0 {
        let x0 = bandLeft + CGFloat(column) * checkWidth
        let x1 = x0 + checkWidth
        let top = bandTop + CGFloat(row) * rowHeight
        let bottom = top + rowHeight
        let check = CGMutablePath()
        check.move(to: CGPoint(x: x0, y: top + edgeDrop(x0)))
        check.addQuadCurve(to: CGPoint(x: x1, y: top + edgeDrop(x1)),
                           control: CGPoint(x: (x0 + x1) / 2, y: top + 2 * edgeDrop((x0 + x1) / 2) - (edgeDrop(x0) + edgeDrop(x1)) / 2))
        check.addLine(to: CGPoint(x: x1, y: bottom + edgeDrop(x1)))
        check.addQuadCurve(to: CGPoint(x: x0, y: bottom + edgeDrop(x0)),
                           control: CGPoint(x: (x0 + x1) / 2, y: bottom + 2 * edgeDrop((x0 + x1) / 2) - (edgeDrop(x0) + edgeDrop(x1)) / 2))
        check.closeSubpath()
        cg.addPath(check)
        cg.fillPath()
    }
}
cg.restoreGState()
// Thin red piping above the band.
cg.saveGState()
let piping = CGMutablePath()
piping.move(to: CGPoint(x: bandLeft - 4, y: bandTop))
piping.addQuadCurve(to: CGPoint(x: bandRight + 4, y: bandTop), control: CGPoint(x: 512, y: bandTop + sag * 2))
cg.addPath(piping)
cg.setStrokeColor(signal.cgColor)
cg.setLineWidth(12)
cg.setLineCap(.round)
cg.strokePath()
cg.restoreGState()

// Visor: glossy black, wider than the band, curving down.
let visor = CGMutablePath()
visor.move(to: CGPoint(x: bandLeft - 18, y: bandBottom - 6))
visor.addQuadCurve(to: CGPoint(x: bandRight + 18, y: bandBottom - 6), control: CGPoint(x: 512, y: bandBottom - 6 + sag * 2))
visor.addCurve(to: CGPoint(x: bandLeft - 18, y: bandBottom - 6), control1: CGPoint(x: 700, y: 790), control2: CGPoint(x: 324, y: 790))
visor.closeSubpath()
cg.saveGState()
cg.setShadow(offset: CGSize(width: 0, height: 12), blur: 24, color: NSColor.black.withAlphaComponent(0.6).cgColor)
cg.addPath(visor)
cg.setFillColor(ink.cgColor)
cg.fillPath()
cg.restoreGState()
fill(visor, with: [NSColor(white: 0.30, alpha: 1), ink, NSColor(white: 0.02, alpha: 1)],
     from: CGPoint(x: 512, y: bandBottom), to: CGPoint(x: 512, y: 760))
// Shine along the visor.
cg.saveGState()
let shine = CGMutablePath()
shine.move(to: CGPoint(x: 330, y: 690))
shine.addQuadCurve(to: CGPoint(x: 694, y: 690), control: CGPoint(x: 512, y: 728))
cg.addPath(shine)
cg.setStrokeColor(NSColor.white.withAlphaComponent(0.28).cgColor)
cg.setLineWidth(9)
cg.setLineCap(.round)
cg.strokePath()
cg.restoreGState()

// MARK: Badge: a red shield on the front with two arrows (traffic going both ways).

let badgeCenterX: CGFloat = 512
let badgeTop: CGFloat = 388
let badgeWidth: CGFloat = 176
let badgeHeight: CGFloat = 206
func shieldPath(inset: CGFloat) -> CGPath {
    let left = badgeCenterX - badgeWidth / 2 + inset
    let right = badgeCenterX + badgeWidth / 2 - inset
    let top = badgeTop + inset
    let bottom = badgeTop + badgeHeight - inset
    let shoulder = top + (bottom - top) * 0.42
    let path = CGMutablePath()
    path.move(to: CGPoint(x: badgeCenterX, y: top))
    path.addQuadCurve(to: CGPoint(x: right, y: top + 18 - inset * 0.2), control: CGPoint(x: badgeCenterX + 52, y: top + 26))
    path.addLine(to: CGPoint(x: right, y: shoulder))
    path.addCurve(to: CGPoint(x: badgeCenterX, y: bottom), control1: CGPoint(x: right, y: shoulder + 70), control2: CGPoint(x: badgeCenterX + 46, y: bottom - 26))
    path.addCurve(to: CGPoint(x: left, y: shoulder), control1: CGPoint(x: badgeCenterX - 46, y: bottom - 26), control2: CGPoint(x: left, y: shoulder + 70))
    path.addLine(to: CGPoint(x: left, y: top + 18 - inset * 0.2))
    path.addQuadCurve(to: CGPoint(x: badgeCenterX, y: top), control: CGPoint(x: badgeCenterX - 52, y: top + 26))
    path.closeSubpath()
    return path
}
let shieldOuter = shieldPath(inset: 0)
cg.saveGState()
cg.setShadow(offset: CGSize(width: 0, height: 8), blur: 16, color: NSColor.black.withAlphaComponent(0.45).cgColor)
cg.addPath(shieldOuter)
cg.setFillColor(paper.cgColor)
cg.fillPath()
cg.restoreGState()
let shieldInner = shieldPath(inset: 14)
fill(shieldInner, with: [signal, signalDark], from: CGPoint(x: 512, y: badgeTop), to: CGPoint(x: 512, y: badgeTop + badgeHeight))

// Arrows: right on top, left below.
func arrow(y: CGFloat, pointingRight: Bool) {
    let half: CGFloat = 50
    let tail = pointingRight ? badgeCenterX - half : badgeCenterX + half
    let tip = pointingRight ? badgeCenterX + half : badgeCenterX - half
    let head: CGFloat = pointingRight ? -24 : 24
    let path = CGMutablePath()
    path.move(to: CGPoint(x: tail, y: y))
    path.addLine(to: CGPoint(x: tip, y: y))
    path.move(to: CGPoint(x: tip + head, y: y - 22))
    path.addLine(to: CGPoint(x: tip, y: y))
    path.addLine(to: CGPoint(x: tip + head, y: y + 22))
    cg.saveGState()
    cg.addPath(path)
    cg.setStrokeColor(paper.cgColor)
    cg.setLineWidth(15)
    cg.setLineCap(.round)
    cg.setLineJoin(.round)
    cg.strokePath()
    cg.restoreGState()
}
arrow(y: badgeTop + 76, pointingRight: true)
arrow(y: badgeTop + 128, pointingRight: false)

NSGraphicsContext.restoreGraphicsState()
guard let png = bitmap.representation(using: .png, properties: [:]) else { fatalError("Could not encode PNG") }
try png.write(to: URL(fileURLWithPath: outputPath))
print("Wrote \(outputPath) (\(pixels) px)")
