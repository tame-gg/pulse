import AppKit

/// Custom Pulse menu bar glyph — rounded CPU die with a soft activity pulse.
enum PulseMenuBarIcon {
    static func image(size: NSSize) -> NSImage {
        let image = NSImage(size: size, flipped: false) { rect in
            let inset = rect.insetBy(dx: 1.5, dy: 1.5)
            let path = NSBezierPath(roundedRect: inset, xRadius: 3.2, yRadius: 3.2)
            NSColor.labelColor.setStroke()
            path.lineWidth = 1.2
            path.stroke()

            // Inner core
            let core = inset.insetBy(dx: 3.2, dy: 3.2)
            let corePath = NSBezierPath(roundedRect: core, xRadius: 1.6, yRadius: 1.6)
            NSColor.labelColor.withAlphaComponent(0.85).setFill()
            corePath.fill()

            // Activity ticks
            NSColor.labelColor.setStroke()
            let midX = rect.midX
            let midY = rect.midY
            let tick = NSBezierPath()
            tick.move(to: NSPoint(x: midX, y: rect.minY + 0.5))
            tick.line(to: NSPoint(x: midX, y: rect.minY + 2.4))
            tick.move(to: NSPoint(x: midX, y: rect.maxY - 0.5))
            tick.line(to: NSPoint(x: midX, y: rect.maxY - 2.4))
            tick.move(to: NSPoint(x: rect.minX + 0.5, y: midY))
            tick.line(to: NSPoint(x: rect.minX + 2.4, y: midY))
            tick.move(to: NSPoint(x: rect.maxX - 0.5, y: midY))
            tick.line(to: NSPoint(x: rect.maxX - 2.4, y: midY))
            tick.lineWidth = 1.0
            tick.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }
}
