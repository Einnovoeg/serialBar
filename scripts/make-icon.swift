import AppKit

// Draws serialBar's app icon: a DB9 serial port connector. The shape is a
// D-sub trapezoid metal shell with nine gold pins (5 on top, 4 below) and two
// screw standoffs, on a dark rounded plate with a teal edge light.
//
// A serial port is the clearest symbol for this app. It is not a cable.
//
// Usage: swift make-icon.swift <output.png> [size]

let arguments = CommandLine.arguments
let outputPath = arguments.count > 1 ? arguments[1] : "/tmp/serialBar-icon.png"
let size = arguments.count > 2 ? CGFloat(Double(arguments[2]) ?? 1024) : 1024

// Draw in a fixed 1024 x 1024 design space, then scale once to the pixel size.
let design: CGFloat = 1024

let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()
guard let context = NSGraphicsContext.current?.cgContext else { exit(1) }
context.setShouldAntialias(true)
context.scaleBy(x: size / design, y: size / design)

// MARK: - Plate

// Keep about a 4% transparent margin so the icon sits well in the Dock.
let plate = NSRect(x: 40, y: 40, width: 944, height: 944)
let platePath = NSBezierPath(roundedRect: plate, xRadius: 210, yRadius: 210)

let plateBottom = NSColor(calibratedRed: 0.043, green: 0.070, blue: 0.082, alpha: 1)
let plateTop = NSColor(calibratedRed: 0.090, green: 0.130, blue: 0.150, alpha: 1)
NSGradient(starting: plateBottom, ending: plateTop)?.draw(in: platePath, angle: 90)

let teal = NSColor(calibratedRed: 0.100, green: 0.780, blue: 0.710, alpha: 1)
let gold = NSColor(calibratedRed: 0.96, green: 0.78, blue: 0.30, alpha: 1)
let goldEdge = NSColor(calibratedRed: 0.62, green: 0.44, blue: 0.10, alpha: 1)

// MARK: - D-sub shell (trapezoid, wider at the top)

let shell = NSBezierPath()
let topY: CGFloat = 742, bottomY: CGFloat = 372
let topLeft: CGFloat = 190, topRight: CGFloat = 834
let bottomLeft: CGFloat = 286, bottomRight: CGFloat = 738
let corner: CGFloat = 54

// Rounded trapezoid with quadratic corners.
shell.move(to: CGPoint(x: (topLeft + topRight) / 2, y: topY))
shell.line(to: CGPoint(x: topRight - corner, y: topY))
shell.curve(to: CGPoint(x: topRight, y: topY - corner), controlPoint1: CGPoint(x: topRight - corner * 0.45, y: topY), controlPoint2: CGPoint(x: topRight, y: topY - corner * 0.45))
shell.line(to: CGPoint(x: bottomRight, y: bottomY + corner))
shell.curve(to: CGPoint(x: bottomRight - corner, y: bottomY), controlPoint1: CGPoint(x: bottomRight, y: bottomY + corner * 0.45), controlPoint2: CGPoint(x: bottomRight - corner * 0.45, y: bottomY))
shell.line(to: CGPoint(x: bottomLeft + corner, y: bottomY))
shell.curve(to: CGPoint(x: bottomLeft, y: bottomY + corner), controlPoint1: CGPoint(x: bottomLeft + corner * 0.45, y: bottomY), controlPoint2: CGPoint(x: bottomLeft, y: bottomY + corner * 0.45))
shell.line(to: CGPoint(x: topLeft, y: topY - corner))
shell.curve(to: CGPoint(x: topLeft + corner, y: topY), controlPoint1: CGPoint(x: topLeft, y: topY - corner * 0.45), controlPoint2: CGPoint(x: topLeft + corner * 0.45, y: topY))
shell.close()

// Brushed metal shell with a soft shadow.
context.saveGState()
context.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: NSColor.black.withAlphaComponent(0.45).cgColor)
let metalDark = NSColor(calibratedRed: 0.40, green: 0.45, blue: 0.49, alpha: 1)
let metalLight = NSColor(calibratedRed: 0.82, green: 0.86, blue: 0.89, alpha: 1)
NSGradient(starting: metalDark, ending: metalLight)?.draw(in: shell, angle: 70)
context.restoreGState()
NSColor(calibratedRed: 0.16, green: 0.20, blue: 0.23, alpha: 1).setStroke()
shell.lineWidth = 10
shell.stroke()

// Teal edge light just inside the shell.
let rim = shell.copy() as! NSBezierPath
rim.lineWidth = 5
teal.withAlphaComponent(0.55).setStroke()
rim.stroke()

// MARK: - Screw standoffs on the left and right

func drawScrew(x: CGFloat, y: CGFloat) {
    let outer = NSBezierPath(ovalIn: NSRect(x: x - 34, y: y - 34, width: 68, height: 68))
    NSColor(calibratedRed: 0.30, green: 0.34, blue: 0.37, alpha: 1).setFill()
    outer.fill()
    NSColor(calibratedRed: 0.58, green: 0.62, blue: 0.66, alpha: 1).setStroke()
    outer.lineWidth = 6
    outer.stroke()
    let slot = NSBezierPath()
    slot.move(to: CGPoint(x: x - 18, y: y))
    slot.line(to: CGPoint(x: x + 18, y: y))
    NSColor(calibratedRed: 0.12, green: 0.15, blue: 0.17, alpha: 1).setStroke()
    slot.lineWidth = 10
    slot.lineCapStyle = .round
    slot.stroke()
}
drawScrew(x: 222, y: 668)
drawScrew(x: 802, y: 450)

// MARK: - Inner cavity

let cavity = NSBezierPath()
let cTopY: CGFloat = 676, cBottomY: CGFloat = 438
let cTopLeft: CGFloat = 268, cTopRight: CGFloat = 756
let cBottomLeft: CGFloat = 336, cBottomRight: CGFloat = 688
cavity.move(to: CGPoint(x: cTopLeft + 20, y: cTopY))
cavity.line(to: CGPoint(x: cTopRight - 20, y: cTopY))
cavity.curve(to: CGPoint(x: cTopRight, y: cTopY - 20), controlPoint1: CGPoint(x: cTopRight - 8, y: cTopY), controlPoint2: CGPoint(x: cTopRight, y: cTopY - 8))
cavity.line(to: CGPoint(x: cBottomRight, y: cBottomY + 26))
cavity.curve(to: CGPoint(x: cBottomRight - 26, y: cBottomY), controlPoint1: CGPoint(x: cBottomRight, y: cBottomY + 8), controlPoint2: CGPoint(x: cBottomRight - 8, y: cBottomY))
cavity.line(to: CGPoint(x: cBottomLeft + 26, y: cBottomY))
cavity.curve(to: CGPoint(x: cBottomLeft, y: cBottomY + 26), controlPoint1: CGPoint(x: cBottomLeft + 8, y: cBottomY), controlPoint2: CGPoint(x: cBottomLeft, y: cBottomY + 8))
cavity.line(to: CGPoint(x: cTopLeft, y: cTopY - 20))
cavity.curve(to: CGPoint(x: cTopLeft + 20, y: cTopY), controlPoint1: CGPoint(x: cTopLeft, y: cTopY - 8), controlPoint2: CGPoint(x: cTopLeft + 8, y: cTopY))
cavity.close()

NSColor(calibratedRed: 0.060, green: 0.080, blue: 0.092, alpha: 1).setFill()
cavity.fill()
NSColor(calibratedRed: 0.22, green: 0.26, blue: 0.29, alpha: 1).setStroke()
cavity.lineWidth = 6
cavity.stroke()

// MARK: - Gold pins (DB9: 5 on top, 4 below)

let pinRadius: CGFloat = 25

func drawPin(at center: CGPoint) {
    let pin = NSBezierPath(ovalIn: NSRect(
        x: center.x - pinRadius,
        y: center.y - pinRadius,
        width: pinRadius * 2,
        height: pinRadius * 2
    ))
    gold.setFill()
    pin.fill()
    goldEdge.setStroke()
    pin.lineWidth = 5
    pin.stroke()
    // Small highlight for a metal look.
    let shine = NSBezierPath(ovalIn: NSRect(
        x: center.x - 11,
        y: center.y + 4,
        width: 11,
        height: 11
    ))
    NSColor.white.withAlphaComponent(0.6).setFill()
    shine.fill()
}

// Top row: 5 pins.
for index in 0..<5 {
    let x = 512 + CGFloat(index - 2) * 74
    drawPin(at: CGPoint(x: x, y: 594))
}
// Bottom row: 4 pins, between the top pins.
for index in 0..<4 {
    let x = 512 + (CGFloat(index) - 1.5) * 74
    drawPin(at: CGPoint(x: x, y: 496))
}

// MARK: - Rim

NSColor(calibratedRed: 0.14, green: 0.19, blue: 0.22, alpha: 1).setStroke()
platePath.lineWidth = 4
platePath.stroke()

image.unlockFocus()

guard let tiff = image.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiff),
      let png = bitmap.representation(using: .png, properties: [:]) else { exit(1) }
try png.write(to: URL(fileURLWithPath: outputPath))
print("wrote \(outputPath) at \(Int(size))x\(Int(size))")
