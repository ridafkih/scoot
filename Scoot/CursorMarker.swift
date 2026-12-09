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

struct CursorSpring {

    var position: NSPoint

    var velocity = CGVector.zero

    var target: NSPoint

    let angularFrequency: CGFloat = 28

    var isSettled: Bool {
        abs(position.x - target.x) < 0.25 &&
            abs(position.y - target.y) < 0.25 &&
            hypot(velocity.dx, velocity.dy) < 4
    }

    init(at location: NSPoint) {
        position = location
        target = location
    }

    mutating func snap(to location: NSPoint) {
        position = location
        target = location
        velocity = .zero
    }

    mutating func step(by deltaTime: CGFloat) {
        let decay = exp(-angularFrequency * deltaTime)

        func advance(_ displacement: CGFloat, _ speed: CGFloat) -> (CGFloat, CGFloat) {
            let drift = speed + angularFrequency * displacement
            return (
                (displacement + drift * deltaTime) * decay,
                (speed - angularFrequency * drift * deltaTime) * decay
            )
        }

        let (x, dx) = advance(position.x - target.x, velocity.dx)
        let (y, dy) = advance(position.y - target.y, velocity.dy)

        position = NSPoint(x: target.x + x, y: target.y + y)
        velocity = CGVector(dx: dx, dy: dy)

        if isSettled {
            snap(to: target)
        }
    }

}

@MainActor
final class CursorMarker: NSObject {

    static let ghostOpacity: CGFloat = 0.2

    private let window = CursorMarkerWindow()

    private let ghost = CursorMarkerWindow()

    private var spring = CursorSpring(at: NSEvent.mouseLocation)

    private var displayLink: AnyObject?

    private var fallbackTimer: Timer?

    private var lastFrameTime: CFTimeInterval?

    private var globalMonitor: Any?

    private var localMonitor: Any?

    private let trackedEvents: NSEvent.EventTypeMask = [
        .mouseMoved,
        .leftMouseDragged,
        .rightMouseDragged,
        .otherMouseDragged,
    ]

    override init() {
        super.init()
        ghost.alphaValue = CursorMarker.ghostOpacity
        window.level = NSWindow.Level(rawValue: ghost.level.rawValue + 1)
    }

    func show() {
        snap(to: NSEvent.mouseLocation)
        window.orderFrontRegardless()
        SystemCursor.hide()

        guard globalMonitor == nil else {
            return
        }

        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: trackedEvents) { [weak self] event in
            self?.follow(event)
        }

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: trackedEvents) { [weak self] event in
            self?.follow(event)
            return event
        }
    }

    func hide() {
        stopAnimating()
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

    private func follow(_ event: NSEvent) {
        if event.cgEvent?.isFromScoot == true {
            glide(to: NSEvent.mouseLocation)
        } else {
            snap(to: NSEvent.mouseLocation)
        }
    }

    private func snap(to location: NSPoint) {
        stopAnimating()
        spring.snap(to: location)
        window.moveTip(to: location)
    }

    private func glide(to location: NSPoint) {
        spring.target = location
        ghost.moveTip(to: location)
        ghost.orderFrontRegardless()
        startAnimating()
    }

    private func startAnimating() {
        guard displayLink == nil && fallbackTimer == nil else {
            return
        }

        lastFrameTime = nil

        if #available(macOS 14.0, *), let view = window.contentView {
            let link = view.displayLink(target: self, selector: #selector(frame(_:)))
            link.add(to: .main, forMode: .common)
            displayLink = link
        } else {
            let timer = Timer(timeInterval: 1.0 / 120.0, repeats: true) { [weak self] _ in
                self?.advance(to: CACurrentMediaTime())
            }
            RunLoop.main.add(timer, forMode: .common)
            fallbackTimer = timer
        }
    }

    private func stopAnimating() {
        if #available(macOS 14.0, *) {
            (displayLink as? CADisplayLink)?.invalidate()
        }
        displayLink = nil
        fallbackTimer?.invalidate()
        fallbackTimer = nil
        lastFrameTime = nil
        ghost.orderOut(nil)
    }

    @available(macOS 14.0, *)
    @objc private func frame(_ link: CADisplayLink) {
        advance(to: link.targetTimestamp)
    }

    private func advance(to time: CFTimeInterval) {
        let deltaTime = lastFrameTime.map { time - $0 } ?? 1.0 / 120.0
        lastFrameTime = time

        spring.step(by: CGFloat(max(0, deltaTime)))
        window.moveTip(to: spring.position)

        if spring.isSettled {
            stopAnimating()
        }
    }

}
