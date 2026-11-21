import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import Foundation

// Usage: make-icon <out.png>   (renders a 1024x1024 app icon)
// Minimal palette: graphite, off-white, one orange accent.
let S = 1024
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: S, height: S, bitsPerComponent: 8, bytesPerRow: 0,
                    space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: cs, components: [r/255, g/255, b/255, a])!
}
let ink = rgb(236, 238, 242)          // off-white
let ember = (core: rgb(255, 196, 120), mid: rgb(255, 122, 40), edge: rgb(255, 122, 40, 0))

// Tile (macOS icon grid: 824pt square centred in 1024)
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 28, color: rgb(0, 0, 0, 0.35))
ctx.setFillColor(rgb(20, 21, 26))
ctx.addPath(tilePath); ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(tilePath); ctx.clip()
let bg = CGGradient(colorsSpace: cs, colors: [rgb(38, 40, 48), rgb(16, 17, 21)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
// wide soft ember halo behind the chip
let halo = CGGradient(colorsSpace: cs, colors: [rgb(255, 122, 40, 0.30), rgb(255, 122, 40, 0)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(halo, startCenter: CGPoint(x: 512, y: 512), startRadius: 0,
                       endCenter: CGPoint(x: 512, y: 512), endRadius: 420, options: [])
ctx.restoreGState()

// Chip geometry
let chip = CGRect(x: 512 - 190, y: 512 - 190, width: 380, height: 380)
let chipPath = CGPath(roundedRect: chip, cornerWidth: 78, cornerHeight: 78, transform: nil)

// Pins: 3 per side
ctx.setFillColor(ink)
let pinW: CGFloat = 34, pinL: CGFloat = 74, gap: CGFloat = 8
for i in -1...1 {
    let o = CGFloat(i) * 112
    for r in [
        CGRect(x: 512 + o - pinW/2, y: chip.maxY + gap, width: pinW, height: pinL),            // top
        CGRect(x: 512 + o - pinW/2, y: chip.minY - gap - pinL, width: pinW, height: pinL),     // bottom
        CGRect(x: chip.minX - gap - pinL, y: 512 + o - pinW/2, width: pinL, height: pinW),     // left
        CGRect(x: chip.maxX + gap, y: 512 + o - pinW/2, width: pinL, height: pinW),            // right
    ] {
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: 12, cornerHeight: 12, transform: nil)); ctx.fillPath()
    }
}

// Chip body
ctx.setFillColor(rgb(24, 25, 31))
ctx.addPath(chipPath); ctx.fillPath()
ctx.setStrokeColor(ink)
ctx.setLineWidth(26)
ctx.addPath(chipPath); ctx.strokePath()

// Hot spot: ember glow clipped inside the chip, with a small solid die at the centre
ctx.saveGState()
ctx.addPath(chipPath); ctx.clip()
let glow = CGGradient(colorsSpace: cs, colors: [ember.core, ember.mid, ember.edge] as CFArray, locations: [0, 0.35, 1])!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 512, y: 512), startRadius: 0,
                       endCenter: CGPoint(x: 512, y: 512), endRadius: 190, options: [])
ctx.restoreGState()

let die = CGRect(x: 512 - 52, y: 512 - 52, width: 104, height: 104)
ctx.setFillColor(rgb(255, 214, 160))
ctx.addPath(CGPath(roundedRect: die, cornerWidth: 26, cornerHeight: 26, transform: nil)); ctx.fillPath()

let out = URL(fileURLWithPath: CommandLine.arguments[1])
let dest = CGImageDestinationCreateWithURL(out as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
CGImageDestinationFinalize(dest)
