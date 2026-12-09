import Cocoa

final class CursorMarkerView: NSView {

    static let padding: CGFloat = 6

    override var isFlipped: Bool {
        true
    }

    override func draw(_ dirtyRect: NSRect) {
        let inset = CursorMarkerView.padding

        let pointer = NSBezierPath()
        pointer.move(to: NSPoint(x: inset, y: inset))
        pointer.line(to: NSPoint(x: inset, y: inset + 20))
        pointer.line(to: NSPoint(x: inset + 5.5, y: inset + 15))
        pointer.line(to: NSPoint(x: inset + 14, y: inset + 15))
        pointer.close()
        pointer.lineJoinStyle = .round
        pointer.lineWidth = 2

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        shadow.shadowBlurRadius = 3
        shadow.set()
        NSColor.controlAccentColor.setFill()
        pointer.fill()
        NSGraphicsContext.restoreGraphicsState()

        NSColor.white.setStroke()
        pointer.stroke()
    }

}

final class CursorMarkerWindow: NSPanel {

    init() {
        let size = CursorMarkerView.padding * 2 + 22
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: size, height: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        contentView = CursorMarkerView(frame: NSRect(x: 0, y: 0, width: size, height: size))
    }

    override var canBecomeKey: Bool {
        false
    }

    override var canBecomeMain: Bool {
        false
    }

    func moveTip(to location: NSPoint) {
        setFrameOrigin(NSPoint(
            x: location.x - CursorMarkerView.padding,
            y: location.y + CursorMarkerView.padding - frame.height
        ))
    }

}

final class CursorMarker {

    private let window = CursorMarkerWindow()

    private var globalMonitor: Any?

    private var localMonitor: Any?

    private let trackedEvents: NSEvent.EventTypeMask = [
        .mouseMoved,
        .leftMouseDragged,
        .rightMouseDragged,
        .otherMouseDragged,
    ]

    func show() {
        window.moveTip(to: NSEvent.mouseLocation)
        window.orderFrontRegardless()
        SystemCursor.hide()

        guard globalMonitor == nil else {
            return
        }

        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: trackedEvents) { [weak self] _ in
            self?.window.moveTip(to: NSEvent.mouseLocation)
        }

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: trackedEvents) { [weak self] event in
            self?.window.moveTip(to: NSEvent.mouseLocation)
            return event
        }
    }

    func hide() {
        window.orderOut(nil)
        SystemCursor.show()

        if let globalMonitor = globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
        }

        if let localMonitor = localMonitor {
            NSEvent.removeMonitor(localMonitor)
        }

        globalMonitor = nil
        localMonitor = nil
    }

}
