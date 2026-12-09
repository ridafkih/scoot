import Cocoa
import OSLog

extension KeyboardInputWindow: NSWindowDelegate {

    func windowDidResignKey(_ notification: Notification) {
        #if DEBUG
        OSLog.main.debug("KeyboardInputWindow windowDidResignKey")
        #endif

        stopMonitoringScrollEvents()

        if isVisible {
            DispatchQueue.main.async {
                guard self.isVisible && !self.isKeyWindow else {
                    return
                }
                self.makeKeyAndOrderFront(nil)
            }
            return
        }

        stopMonitoringPhysicalClicks()
        hideJumpViews()
        appDelegate?.cursorMarker.hide()

        currentNode = nil
        appDelegate?.updateMenuBarStatusItemForInactiveState()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        #if DEBUG
        OSLog.main.debug("KeyboardInputWindow windowDidBecomeKey")
        #endif

        startMonitoringScrollEvents()
        startMonitoringPhysicalClicks()
        appDelegate?.cursorMarker.show()

        appDelegate?.updateMenuBarStatusItemForActiveState()
    }

}
