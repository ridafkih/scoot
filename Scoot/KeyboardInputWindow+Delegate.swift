import Cocoa
import OSLog

extension KeyboardInputWindow: NSWindowDelegate {

    func windowDidResignKey(_ notification: Notification) {
        #if DEBUG
        OSLog.main.debug("KeyboardInputWindow windowDidResignKey")
        #endif

        stopMonitoringScrollEvents()

        if isKeepingFocusThroughClick {
            isKeepingFocusThroughClick = false
            DispatchQueue.main.async {
                self.makeKeyAndOrderFront(nil)
            }
            return
        }
        hideJumpViews()

        currentNode = nil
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
