// Draws the Pigeon app icon: an ivory carrier pigeon in flight on a muted slate tile, with a fine
// engraved border, in the spirit of an old postage stamp.
// Usage: swift Scripts/make-icon.swift <output.png> [size]
// Scripts/build-icon.sh renders all macOS sizes into NetworkInspector/Assets.xcassets/AppIcon.appiconset.
import AppKit

let arguments = CommandLine.arguments
let outputPath = arguments.count > 1 ? arguments[1] : "AppIcon.png"
let pixels = arguments.count > 2 ? Int(arguments[2]) ?? 1024 : 1024

// Palette: pigeon greys and an ivory, nothing saturated.
let slateTop = NSColor(srgbRed: 0.30, green: 0.35, blue: 0.41, alpha: 1)
let slateBottom = NSColor(srgbRed: 0.17, green: 0.20, blue: 0.25, alpha: 1)
let ivory = NSColor(srgbRed: 0.95, green: 0.93, blue: 0.88, alpha: 1)
let ivoryShade = NSColor(srgbRed: 0.83, green: 0.81, blue: 0.76, alpha: 1)
let ink = NSColor(srgbRed: 0.20, green: 0.23, blue: 0.28, alpha: 1)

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
/// Fine detail disappears at small sizes; skip it there.
let isSmall = pixels <= 64

func gradient(_ colors: [NSColor], _ locations: [CGFloat]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors.map(\.cgColor) as CFArray, locations: locations)!
}

func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

// MARK: Tile: Apple's icon grid (824 pt square, 100 pt margin)

let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)
cg.saveGState()
cg.setShadow(offset: CGSize(width: 0, height: 10), blur: 28, color: NSColor.black.withAlphaComponent(0.35).cgColor)
cg.addPath(tilePath)
cg.setFillColor(slateBottom.cgColor)
cg.fillPath()
cg.restoreGState()

cg.saveGState()
cg.addPath(tilePath)
cg.clip()
cg.drawLinearGradient(gradient([slateTop, slateBottom], [0, 1]), start: p(512, 100), end: p(512, 924), options: [])
// A soft light behind the bird, like a lamp on paper.
cg.drawRadialGradient(gradient([ivory.withAlphaComponent(0.10), ivory.withAlphaComponent(0)], [0, 1]),
                      startCenter: p(520, 470), startRadius: 0, endCenter: p(520, 470), endRadius: 420, options: [])
cg.restoreGState()

// Engraved border: one fine ivory line inside the tile.
if !isSmall {
    let inset = tile.insetBy(dx: 38, dy: 38)
    cg.saveGState()
    cg.addPath(CGPath(roundedRect: inset, cornerWidth: 150, cornerHeight: 150, transform: nil))
    cg.setStrokeColor(ivory.withAlphaComponent(0.28).cgColor)
    cg.setLineWidth(5)
    cg.strokePath()
    cg.restoreGState()
}

// MARK: Pigeon, flying up and to the right

// The drawing below is laid out high; this centres it on the tile.
cg.translateBy(x: -6, y: 62)

// Far wing, behind the body.
let farWing = CGMutablePath()
farWing.move(to: p(600, 505))
farWing.addCurve(to: p(705, 245), control1: p(610, 420), control2: p(650, 310))
farWing.addCurve(to: p(735, 225), control1: p(715, 232), control2: p(725, 226))
farWing.addCurve(to: p(708, 335), control1: p(752, 262), control2: p(735, 305))
farWing.addCurve(to: p(675, 425), control1: p(698, 365), control2: p(684, 395))
farWing.addCurve(to: p(650, 505), control1: p(660, 450), control2: p(655, 480))
farWing.closeSubpath()

// Body: head at the right, round chest, tail fan at the left.
let body = CGMutablePath()
body.move(to: p(752, 470))                                                  // brow, at the beak
body.addCurve(to: p(676, 440), control1: p(748, 432), control2: p(705, 420)) // crown
body.addCurve(to: p(560, 520), control1: p(645, 462), control2: p(610, 500)) // nape and back
body.addCurve(to: p(360, 590), control1: p(500, 545), control2: p(420, 565)) // lower back
body.addLine(to: p(258, 578))                                                // tail, upper edge
body.addCurve(to: p(232, 690), control1: p(222, 600), control2: p(210, 660)) // tail fan
body.addLine(to: p(378, 645))                                                // tail, lower edge
body.addCurve(to: p(620, 645), control1: p(455, 680), control2: p(555, 690)) // belly
body.addCurve(to: p(746, 505), control1: p(700, 615), control2: p(748, 570)) // chest
body.addCurve(to: p(752, 470), control1: p(750, 492), control2: p(753, 480)) // throat
body.closeSubpath()

// Beak.
let beak = CGMutablePath()
beak.move(to: p(748, 462))
beak.addCurve(to: p(800, 482), control1: p(770, 462), control2: p(790, 470))
beak.addCurve(to: p(749, 492), control1: p(785, 490), control2: p(765, 494))
beak.closeSubpath()

// Near wing, raised high and swept back, with a scalloped trailing edge for the flight feathers.
let nearWing = CGMutablePath()
nearWing.move(to: p(640, 500))
nearWing.addCurve(to: p(470, 250), control1: p(610, 400), control2: p(550, 310))   // leading edge
nearWing.addCurve(to: p(330, 170), control1: p(420, 215), control2: p(370, 185))
nearWing.addCurve(to: p(318, 178), control1: p(322, 168), control2: p(316, 172))   // wing tip
let scallops: [(CGPoint, CGPoint)] = [                                              // (end, control)
    (p(372, 250), p(330, 225)),
    (p(410, 315), p(372, 292)),
    (p(450, 380), p(410, 360)),
    (p(492, 445), p(450, 427)),
    (p(540, 515), p(493, 490)),
]
for (end, control) in scallops { nearWing.addQuadCurve(to: end, control: control) }
nearWing.addCurve(to: p(640, 500), control1: p(580, 530), control2: p(620, 520))
nearWing.closeSubpath()

// A soft shadow under the whole bird lifts it off the tile.
let bird = CGMutablePath()
bird.addPath(farWing)
bird.addPath(body)
bird.addPath(beak)
bird.addPath(nearWing)
cg.saveGState()
cg.setShadow(offset: CGSize(width: 0, height: 14), blur: 30, color: NSColor.black.withAlphaComponent(0.28).cgColor)
cg.addPath(bird)
cg.setFillColor(ivory.cgColor)
cg.fillPath()
cg.restoreGState()

func fill(_ path: CGPath, _ colors: [NSColor], from start: CGPoint, to end: CGPoint) {
    cg.saveGState()
    cg.addPath(path)
    cg.clip()
    cg.drawLinearGradient(gradient(colors, [0, 1]), start: start, end: end, options: [])
    cg.restoreGState()
}

fill(farWing, [ivoryShade, ivoryShade.blended(withFraction: 0.25, of: slateTop)!], from: p(650, 500), to: p(720, 230))
fill(body, [ivory, ivoryShade], from: p(600, 450), to: p(520, 660))
fill(beak, [ivoryShade, ivoryShade], from: p(750, 470), to: p(800, 480))
fill(nearWing, [ivory, ivory.blended(withFraction: 0.08, of: slateTop)!], from: p(600, 500), to: p(340, 180))

// Fine feather lines and the eye, in the tile's ink.
if !isSmall {
    let feathers = CGMutablePath()
    for (start, end) in [(p(540, 470), p(392, 238)), (p(560, 450), p(430, 260)), (p(585, 432), p(480, 290))] {
        feathers.move(to: start)
        feathers.addQuadCurve(to: end, control: p((start.x + end.x) / 2 + 18, (start.y + end.y) / 2 + 4))
    }
    // Tail feathers.
    feathers.move(to: p(378, 612))
    feathers.addLine(to: p(258, 625))
    feathers.move(to: p(380, 628))
    feathers.addLine(to: p(250, 662))
    cg.saveGState()
    cg.addPath(feathers)
    cg.setStrokeColor(ink.withAlphaComponent(0.22).cgColor)
    cg.setLineWidth(6)
    cg.setLineCap(.round)
    cg.strokePath()
    cg.restoreGState()
}

cg.saveGState()
cg.setFillColor(ink.cgColor)
cg.fillEllipse(in: CGRect(x: 708, y: 452, width: 17, height: 17))
cg.restoreGState()

NSGraphicsContext.restoreGraphicsState()
guard let png = bitmap.representation(using: .png, properties: [:]) else { fatalError("Could not encode PNG") }
try png.write(to: URL(fileURLWithPath: outputPath))
print("Wrote \(outputPath) (\(pixels) px)")
