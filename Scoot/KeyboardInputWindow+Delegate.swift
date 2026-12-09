import Cocoa
import OSLog

extension KeyboardInputWindow: NSWindowDelegate {

    func windowDidResignKey(_ notification: Notification) {
        #if DEBUG
        OSLog.main.debug("KeyboardInputWindow windowDidResignKey")
        #endif

        stopMonitoringScrollEvents()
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
        appDelegate?.cursorMarker.show()

        appDelegate?.updateMenuBarStatusItemForActiveState()
    }

}
