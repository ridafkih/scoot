import Cocoa
import OSLog

extension KeyboardInputWindow: NSWindowDelegate {

    func windowDidResignKey(_ notification: Notification) {
        #if DEBUG
        OSLog.main.debug("KeyboardInputWindow windowDidResignKey")
        #endif

        stopMonitoringScrollEvents()
        hideJumpViews()

        appDelegate?.inputWindow.currentNode = nil
        appDelegate?.updateMenuBarStatusItemForInactiveState()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        #if DEBUG
        OSLog.main.debug("KeyboardInputWindow windowDidBecomeKey")
        #endif

        startMonitoringScrollEvents()

        appDelegate?.updateMenuBarStatusItemForActiveState()
    }

}
