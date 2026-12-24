import AppKit

// Draws serialBar's app icon: a dark rounded plate, a teal signal waveform and
// a DB9-style serial connector with nine gold pins.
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
let tealDim = NSColor(calibratedRed: 0.060, green: 0.520, blue: 0.480, alpha: 1)

// MARK: - Signal waveform under the connector

// A simple pulse train that reads as serial data on a scope.
let wave = NSBezierPath()
let wavePoints: [(CGFloat, CGFloat)] = [
    (150, 238), (330, 238), (356, 238), (378, 360), (404, 128),
    (430, 238), (470, 238), (492, 238), (514, 330), (540, 160),
    (566, 238), (606, 238), (650, 238), (672, 300), (698, 190),
    (724, 238), (874, 238)
]
wave.move(to: CGPoint(x: wavePoints[0].0, y: wavePoints[0].1))
for point in wavePoints.dropFirst() {
    wave.line(to: CGPoint(x: point.0, y: point.1))
}
wave.lineWidth = 26
wave.lineCapStyle = .round
wave.lineJoinStyle = .round

// Soft glow first, then the crisp line.
context.saveGState()
context.setShadow(offset: .zero, blur: 34, color: teal.withAlphaComponent(0.55).cgColor)
tealDim.setStroke()
wave.stroke()
context.restoreGState()
teal.setStroke()
wave.stroke()

// MARK: - Connector body

// A DB9 shell: slightly wider at the top, with rounded corners.
let body = NSBezierPath()
let bx0: CGFloat = 274, bx1: CGFloat = 750
let by0: CGFloat = 440, by1: CGFloat = 720
let topInset: CGFloat = 36
body.move(to: CGPoint(x: bx0 + topInset, y: by1))
body.line(to: CGPoint(x: bx1 - topInset, y: by1))
body.curve(to: CGPoint(x: bx1, y: by1 - 34), controlPoint1: CGPoint(x: bx1 - 10, y: by1), controlPoint2: CGPoint(x: bx1, y: by1 - 14))
body.line(to: CGPoint(x: bx1, y: by0 + 34))
body.curve(to: CGPoint(x: bx1 - 34, y: by0), controlPoint1: CGPoint(x: bx1, y: by0 + 14), controlPoint2: CGPoint(x: bx1 - 12, y: by0))
body.line(to: CGPoint(x: bx0 + 34, y: by0))
body.curve(to: CGPoint(x: bx0, y: by0 + 34), controlPoint1: CGPoint(x: bx0 + 12, y: by0), controlPoint2: CGPoint(x: bx0, y: by0 + 14))
body.line(to: CGPoint(x: bx0, y: by1 - 34))
body.curve(to: CGPoint(x: bx0 + topInset, y: by1), controlPoint1: CGPoint(x: bx0, y: by1 - 14), controlPoint2: CGPoint(x: bx0 + 10, y: by1))
body.close()

// Brushed metal shell.
let metalDark = NSColor(calibratedRed: 0.36, green: 0.40, blue: 0.43, alpha: 1)
let metalLight = NSColor(calibratedRed: 0.76, green: 0.80, blue: 0.83, alpha: 1)
NSGradient(starting: metalDark, ending: metalLight)?.draw(in: body, angle: 72)
NSColor(calibratedRed: 0.18, green: 0.21, blue: 0.23, alpha: 1).setStroke()
body.lineWidth = 6
body.stroke()

// Inner cavity.
let cavityRect = NSRect(x: 322, y: 488, width: 380, height: 184)
let cavity = NSBezierPath(roundedRect: cavityRect, xRadius: 52, yRadius: 52)
NSColor(calibratedRed: 0.070, green: 0.090, blue: 0.100, alpha: 1).setFill()
cavity.fill()
NSColor(calibratedRed: 0.22, green: 0.26, blue: 0.28, alpha: 1).setStroke()
cavity.lineWidth = 5
cavity.stroke()

// MARK: - Gold pins (DB9: 5 on top, 4 below)

let gold = NSColor(calibratedRed: 0.96, green: 0.76, blue: 0.26, alpha: 1)
let goldEdge = NSColor(calibratedRed: 0.66, green: 0.46, blue: 0.10, alpha: 1)
let pinRadius: CGFloat = 20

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
    pin.lineWidth = 4
    pin.stroke()
    // Small highlight for a metal look.
    let shine = NSBezierPath(ovalIn: NSRect(
        x: center.x - 9,
        y: center.y + 2,
        width: 9,
        height: 9
    ))
    NSColor.white.withAlphaComponent(0.55).setFill()
    shine.fill()
}

// Top row: 5 pins.
for index in 0..<5 {
    let x = 512 + CGFloat(index - 2) * 62
    drawPin(at: CGPoint(x: x, y: 622))
}
// Bottom row: 4 pins, between the top pins.
for index in 0..<4 {
    let x = 512 + (CGFloat(index) - 1.5) * 62
    drawPin(at: CGPoint(x: x, y: 552))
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
