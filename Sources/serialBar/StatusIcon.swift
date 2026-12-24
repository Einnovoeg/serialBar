// StatusIcon.swift
//
// Draws the menu bar icon: a small serial port (DB9 connector) outline with
// five pins on the top row and four on the bottom row. It is a template image,
// so macOS tints it for light and dark menu bars.

import AppKit

enum StatusIcon {

    /// Cached template image for the menu bar item.
    static let template: NSImage = make()

    private static func make() -> NSImage {
        // 18 x 18 points is the usual menu bar icon height.
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size)
        image.lockFocus()
        defer { image.unlockFocus() }

        guard let context = NSGraphicsContext.current?.cgContext else { return image }
        context.setShouldAntialias(true)

        // The image is a template: draw only black with full alpha. macOS
        // replaces the colour for the current menu bar style.
        NSColor.black.setStroke()
        NSColor.black.setFill()

        // D-sub shell: wider at the top, narrower at the bottom.
        let shell = NSBezierPath()
        shell.move(to: NSPoint(x: 2.2, y: 13.4))
        shell.line(to: NSPoint(x: 15.8, y: 13.4))
        shell.line(to: NSPoint(x: 13.6, y: 4.6))
        shell.line(to: NSPoint(x: 4.4, y: 4.6))
        shell.close()
        shell.lineWidth = 1.5
        shell.lineJoinStyle = .round
        shell.stroke()

        // Nine pins: 5 on the top row, 4 on the bottom row.
        let radius: CGFloat = 1.05
        for index in 0..<5 {
            let x = 9 + CGFloat(index - 2) * 2.15
            drawPin(at: CGPoint(x: x, y: 10.6), radius: radius)
        }
        for index in 0..<4 {
            let x = 9 + (CGFloat(index) - 1.5) * 2.15
            drawPin(at: CGPoint(x: x, y: 7.4), radius: radius)
        }

        image.isTemplate = true
        return image
    }

    private static func drawPin(at center: CGPoint, radius: CGFloat) {
        let pin = NSBezierPath(ovalIn: NSRect(
            x: center.x - radius,
            y: center.y - radius,
            width: radius * 2,
            height: radius * 2
        ))
        pin.fill()
    }
}
