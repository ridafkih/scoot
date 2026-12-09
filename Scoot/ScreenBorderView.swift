import Cocoa

final class ScreenBorderView: NSView {

    static let lineWidth: CGFloat = 4

    override func draw(_ dirtyRect: NSRect) {
        let inset = ScreenBorderView.lineWidth / 2
        let border = NSBezierPath(rect: bounds.insetBy(dx: inset, dy: inset))
        border.lineWidth = ScreenBorderView.lineWidth
        NSColor.controlAccentColor.withAlphaComponent(0.85).setStroke()
        border.stroke()
    }

}
