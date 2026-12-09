import Cocoa
import OSLog

private let systemShortcutTapCallback: CGEventTapCallBack = { _, type, event, refcon in
    guard let refcon = refcon else {
        return Unmanaged.passUnretained(event)
    }

    let tap = Unmanaged<SystemShortcutTap>.fromOpaque(refcon).takeUnretainedValue()
    let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
    let flags = event.flags

    let consumed = MainActor.assumeIsolated {
        tap.handle(type, keyCode: keyCode, flags: flags)
    }

    return consumed ? nil : Unmanaged.passUnretained(event)
}

@MainActor
final class SystemShortcutTap {

    var onKeyDown: (UInt16, NSEvent.ModifierFlags) -> Bool = { _, _ in false }

    private var port: CFMachPort?

    private var source: CFRunLoopSource?

    func start() {
        guard port == nil else {
            return
        }

        guard let port = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(1 << CGEventType.keyDown.rawValue),
            callback: systemShortcutTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            OSLog.main.error("Could not create the system shortcut event tap.")
            return
        }

        let source = CFMachPortCreateRunLoopSource(nil, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)

        self.port = port
        self.source = source
    }

    func stop() {
        guard let port = port else {
            return
        }

        CGEvent.tapEnable(tap: port, enable: false)

        if let source = source {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }

        CFMachPortInvalidate(port)

        self.port = nil
        self.source = nil
    }

    fileprivate func handle(_ type: CGEventType, keyCode: UInt16, flags: CGEventFlags) -> Bool {
        switch type {
        case .tapDisabledByTimeout:
            if let port = port {
                CGEvent.tapEnable(tap: port, enable: true)
            }
            return false
        case .keyDown:
            let modifiers = NSEvent.ModifierFlags(rawValue: UInt(flags.rawValue))
                .intersection(.deviceIndependentFlagsMask)
                .subtracting([.function, .numericPad])
            return onKeyDown(keyCode, modifiers)
        default:
            return false
        }
    }

}
