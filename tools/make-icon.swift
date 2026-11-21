import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import Foundation

// Usage: make-icon <out.png>   (renders a 1024x1024 app icon)
let S = 1024
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: S, height: S, bitsPerComponent: 8, bytesPerRow: 0,
                    space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: cs, components: [r/255, g/255, b/255, a])!
}

// Tile (macOS icon grid: 824pt square centred in 1024)
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

// Soft drop shadow under tile
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 28, color: rgb(0, 0, 0, 0.35))
ctx.setFillColor(rgb(30, 30, 50))
ctx.addPath(tilePath); ctx.fillPath()
ctx.restoreGState()

// Background gradient: deep navy (top) -> hot orange-red (bottom)
ctx.saveGState()
ctx.addPath(tilePath); ctx.clip()
let bg = CGGradient(colorsSpace: cs, colors: [rgb(24, 32, 72), rgb(88, 44, 120), rgb(240, 90, 50)] as CFArray,
                    locations: [0, 0.5, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
// Glow behind the bulb
let glow = CGGradient(colorsSpace: cs, colors: [rgb(255, 170, 80, 0.55), rgb(255, 120, 60, 0)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 512, y: 290), startRadius: 0,
                       endCenter: CGPoint(x: 512, y: 290), endRadius: 380, options: [])
ctx.restoreGState()

// Thermometer geometry
let cx: CGFloat = 512
let stemW: CGFloat = 130, stemTop: CGFloat = 790, bulbY: CGFloat = 295, bulbR: CGFloat = 135

func thermoPath(inset: CGFloat) -> CGPath {
    let p = CGMutablePath()
    let w = stemW/2 - inset
    p.addRoundedRect(in: CGRect(x: cx - w, y: bulbY, width: w*2, height: stemTop - bulbY),
                     cornerWidth: w, cornerHeight: w)
    p.addEllipse(in: CGRect(x: cx - (bulbR - inset), y: bulbY - (bulbR - inset),
                            width: (bulbR - inset)*2, height: (bulbR - inset)*2))
    return p
}

// Glass body (white)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 18, color: rgb(0, 0, 0, 0.3))
ctx.setFillColor(rgb(250, 250, 255))
ctx.addPath(thermoPath(inset: 0)); ctx.fillPath()
ctx.restoreGState()

// Inner channel (dark)
ctx.setFillColor(rgb(40, 28, 66))
ctx.addPath(thermoPath(inset: 22)); ctx.fillPath()

// Mercury: bulb + column up to ~70%
let mercTop: CGFloat = 620
ctx.saveGState()
ctx.addPath(thermoPath(inset: 22)); ctx.clip()
let hot = CGGradient(colorsSpace: cs, colors: [rgb(255, 205, 70), rgb(255, 90, 40), rgb(225, 30, 60)] as CFArray, locations: [0, 0.5, 1])!
ctx.drawLinearGradient(hot, start: CGPoint(x: 0, y: mercTop), end: CGPoint(x: 0, y: bulbY - bulbR), options: [])
// clip the column above mercTop to dark by redrawing channel
ctx.setFillColor(rgb(40, 28, 66))
ctx.fill(CGRect(x: 0, y: mercTop, width: 1024, height: 1024 - mercTop))
ctx.restoreGState()

// Highlight on bulb
ctx.setFillColor(rgb(255, 255, 255, 0.45))
ctx.fillEllipse(in: CGRect(x: cx - 62, y: bulbY - 30, width: 40, height: 56))

// Tick marks on the right
ctx.setStrokeColor(rgb(250, 250, 255, 0.9))
ctx.setLineCap(.round)
for i in 0..<5 {
    let y = 470 + CGFloat(i) * 80
    let long = i % 2 == 0
    ctx.setLineWidth(18)
    ctx.move(to: CGPoint(x: cx + 105, y: y))
    ctx.addLine(to: CGPoint(x: cx + (long ? 205 : 170), y: y))
    ctx.strokePath()
}

let out = URL(fileURLWithPath: CommandLine.arguments[1])
let dest = CGImageDestinationCreateWithURL(out as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
CGImageDestinationFinalize(dest)
