import Cocoa
import OSLog

extension KeyboardInputWindow: NSWindowDelegate {

    func windowDidResignKey(_ notification: Notification) {
        #if DEBUG
        OSLog.main.debug("KeyboardInputWindow windowDidResignKey")
        #endif

        guard appDelegate?.sessionState.isActive == true else {
            return
        }

        DispatchQueue.main.async {
            guard self.appDelegate?.sessionState.isActive == true, !self.isKeyWindow else {
                return
            }
            self.makeKeyAndOrderFront(nil)
        }
    }

    func windowDidBecomeKey(_ notification: Notification) {
        #if DEBUG
        OSLog.main.debug("KeyboardInputWindow windowDidBecomeKey")
        #endif
    }

}
